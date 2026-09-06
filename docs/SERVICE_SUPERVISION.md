# External service supervision

Kujo Email ships hardened systemd definitions for the HTTPS control plane,
inbound SMTP, authenticated submission, the single-node outbound scheduler,
and the single-node webhook dispatcher. The versioned machine inventory is
`deploy/systemd/manifest.json`. These files establish a production-shaped
supervision contract; they do not make the deployment production-ready until
the live Linux, DNS, certificate, open-relay, delivery, scanner, and load gates
also pass.

## Install layout

Install the Kujo runtime and launcher as `/usr/bin/kujo` and
`/usr/bin/kujo-email`, and install this repository's runtime source read-only at
`/usr/lib/kujo-email`. Every unit sets that directory as its explicit working
directory so Kujo's root-relative `src.*` imports resolve identically after
boot. Install:

```text
deploy/systemd/*.service -> /etc/systemd/system/
deploy/systemd/kujo-email.target -> /etc/systemd/system/
deploy/systemd/kujo-email-drain -> /usr/libexec/kujo-email/kujo-email-drain
deploy/systemd/kujo-email.sysusers -> /usr/lib/sysusers.d/kujo-email.conf
deploy/systemd/kujo-email.env.example -> /etc/kujo-email/email.env
```

The drain helper must be root-owned and mode 0755. The environment file must be
root-owned, group `kujo-email`, and mode 0640. It contains paths and bounded
service settings only. Never put API keys, SMTP passwords, relay passwords,
DKIM private keys, webhook secrets, or provider tokens in it. Those remain in
the existing owner-only private-file/credential contracts.

Create the unprivileged account and private state directory, edit every example
domain/path/value, then validate on the target Linux distribution:

```bash
sudo systemd-sysusers /usr/lib/sysusers.d/kujo-email.conf
sudo install -d -o kujo-email -g kujo-email -m 0700 /var/lib/kujo-email
sudo systemd-analyze verify /etc/systemd/system/kujo-email-*.service
sudo systemctl daemon-reload
```

Initialize domains, keys, credentials, routes, relays, and signed open-relay
evidence as the `kujo-email` user before enabling delivery. The scheduler unit
sets the live-delivery gate, but the Kujo control plane still refuses network
delivery unless every persisted production-readiness gate passes.

## Lifecycle contract

Each unit:

- runs as the unprivileged `kujo-email` account with a `0077` umask;
- exposes only the network address families the service requires;
- gives listener services only `CAP_NET_BIND_SERVICE` rather than root;
- makes the operating-system tree read-only except `/var/lib/kujo-email`;
- denies new privileges, devices, home directories, namespaces, kernel state,
  realtime scheduling, SUID/SGID, and personality changes;
- caps file descriptors and tasks;
- enables only the explicit Kujo production surface required by that unit;
- uses unbounded service mode without accumulating connection results;
- restarts after unexpected exits with a bounded systemd start-rate policy;
- resumes its deterministic control record before startup;
- applies a durable drain request on stop and waits for the main PID to exit
  before systemd sends its final termination signal.

The `kujo-email` launcher selects Kujo's explicit `--scheduler-no-timeout`
mode only for the recognized long-lived server commands used by these units.
Ordinary commands and finite fixture servers retain Kujo's fail-closed
120-second top-level scheduler deadline. No-deadline mode is safe here only
because systemd supplies restart-rate, task, file-descriptor, stop, kill and
drain boundaries, while each Email service independently bounds connections,
workers, socket operations, child processes and leases. Never use this mode to
run arbitrary or untrusted Kujo programs.

The stop helper accepts only bounded service identifiers, numeric PIDs and a
1..600 second deadline. It executes no shell expression from those values.
Inbound/submission/scheduler get 330 seconds, HTTPS gets 90 seconds, and the
webhook dispatcher gets 60 seconds. A timeout
returns failure so the forced shutdown is visible in the journal and must be
followed by lease/spool recovery inspection.

Start and inspect the five-service target:

```bash
sudo systemctl enable --now kujo-email.target
systemctl --no-pager --full status \
  kujo-email-https.service \
  kujo-email-smtp-inbound.service \
  kujo-email-smtp-submission.service \
  kujo-email-scheduler.service \
  kujo-email-webhook.service
sudo -u kujo-email /usr/bin/kujo-email server control status \
  --service-id scheduler:outbound
sudo -u kujo-email /usr/bin/kujo-email server control status \
  --service-id webhook:dispatcher
```

## ClamAV ordering

ClamAV unit names differ across distributions. Add a distribution-specific
drop-in for `kujo-email-smtp-inbound.service` with `After=` and `Requires=` for
the local daemon. Do not point Email at a remote TCP scanner: ClamAV's TCP
protocol is unauthenticated and the Email adapter refuses non-loopback hosts.
Verify signatures are current and configure bounded daemon limits before
starting inbound SMTP.

## Rolling upgrade

Stop the target or each unit through systemd. `ExecStop` durably drains new
work and waits for active workers. Back up state, install the new read-only
source/binary, run the migration/readiness checks, reload systemd if unit files
changed, and start the target. `ExecStartPre` explicitly resumes each service.
Inspect `server control status`, queue leases, SMTP spool recovery plans and
journal failures before restoring traffic.

Do not use `kill -9` as an upgrade procedure. If the host dies, run the
documented queue, upload, SMTP-spool, webhook and delivery-execution recovery
checks before starting workers.

## Evidence boundary

`tests/systemd_supervision.sh` validates all unit hardening settings,
environment references, gates, capability separation, target membership,
versioned manifest/schema, drain argument rejection, successful drain waiting,
and bounded drain timeout behavior. The webhook-specific suite additionally
proves bounded simultaneous signed dispatch, pause/resume/drain, strict result
schemas and killed-child lease-expiry recovery.

`tests/systemd_live_colima.sh` installs the current Linux Kujo binary, launcher,
read-only Email source, environment, ephemeral TLS fixture and all five units
into a local x86-64 Ubuntu 24.04 systemd VM. It runs `systemd-analyze verify`,
checks unprivileged identities, working directories and loopback listeners,
soaks every service for 130 seconds, forces and observes an automatic webhook
restart, stops/starts the VM and verifies enabled-service recovery. The
schema-valid content-free receipt is `evidence/systemd-live/receipt.json`; raw
output remains in Muzzle run
`systemd-live-certification-1788655247505-b09b37d992454239bf14b8d9ab60ff05`.

This clears the local Linux activation/restart/reboot gate. It does not prove a
public listener, production certificates, DNS/PTR, ClamAV unit ordering,
provider-host reboot semantics or Internet traffic. Those remain explicit
target-environment gates. The larger campaign in
`evidence/sustained-hardening/` separately proves the selected service mode can
run beyond the former top-level 120-second deadline.
