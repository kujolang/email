# Kujo Email v1 production-certification handoff

Status: **blocked pending operator-selected external infrastructure and authority**  
Repository: `kujolang/email`  
Branch: `main`  
Local implementation baseline: all six PackWrite phases and the bounded local
hardening gates in `agent/TODO.md` pass.  
Production status: **NOT READY FOR INTERNET EXPOSURE OR PRODUCTION SEND**.

The September 25–26 hardening pass is pushed at Email `f55e4c5`, with verified
program snapshot `bc188e2`. Uninterrupted `make verify`, 142/142 product Eval,
four strict Specs, PackWrite and all 20 configured Loop gates pass. Workcell
passes 21 top-level invocations and 14 controlled child starts with network
disabled. The host/Workcell binaries have known hashes but unknown source
attribution; acceptance on a selected source-pinned operator runtime remains
required. Historical callback fixes and earlier verification remain in
`evidence/runtime-followup/README.md`, `docs/PRODUCTION_READINESS.md` and
`agent/TODO.md` for final-run status and limits. This document tracks the ten
external gates; it is not an assertion that all local work is done.

The [September 26 provider refresh](../docs/PROVIDER_REQUIREMENTS_2026-09-26.md)
rechecks Google/Microsoft guidance; direct Yahoo retrieval remains rate-limited.
The operator input sheet below has not been supplied. Repository-local receipts
cannot establish any of these deployment identities or external results.

This is the review and execution document for the work that cannot be completed
with repository-local fixtures. Work through the gates in order. Do not check a
gate merely because configuration exists: retain machine evidence proving the
external behavior.

## 1. Operator input sheet

Fill in identifiers and secret-file locations only. Never paste credential,
token, private-key, database-password, or backup-key values into this file,
chat, command arguments, Git, RunLedger, Muzzle summaries, or normal trace
output.

- [ ] Authorization to create billable infrastructure and mutate public DNS is explicit.
- [ ] Public test domain: `<domain>`
- [ ] Mail hostname: `<mail-host>`
- [ ] MTA-STS hostname: `mta-sts.<domain>` or `<approved-host>`
- [ ] Public host/provider and region: `<provider/region>`
- [ ] Stable public IPv4: `<address>`
- [ ] Stable public IPv6, or explicit IPv6-disabled decision: `<address/decision>`
- [ ] PTR/rDNS control owner and requested value: `<owner/value>`
- [ ] DNS provider and exact zone: `<provider/zone>`
- [ ] DNS credential file on target host: `<mode-0600 absolute path>`
- [ ] TLS certificate/key files: `<mode-0600 absolute paths>`
- [ ] S3-compatible provider, region, endpoint, bucket, and prefix: `<values>`
- [ ] S3 configuration and credential files: `<mode-0600 absolute paths>`
- [ ] S3 encryption, versioning, lifecycle, and access-log policy approved: `<references>`
- [ ] PostgreSQL provider, version, region, primary target, and disposable restore target: `<values>`
- [ ] PostgreSQL URL, CA, and libpq service files: `<mode-0600 absolute paths>`
- [ ] Database backup root and encryption-key file: `<paths; key stored separately>`
- [ ] Authenticated relay provider/host/port/server-name: `<values>`
- [ ] Relay credential file: `<mode-0600 absolute path>`
- [ ] Separately administered external relay-probe host and public source IP: `<values>`
- [ ] Controlled outbound test recipients at major destinations: `<addresses/reference>`
- [ ] Controlled inbound sender and webhook receiver: `<addresses/HTTPS endpoint>`
- [ ] Google Postmaster enrollment and credential file: `<domain/path>`
- [ ] Yahoo Complaint Feedback Loop enrollment and report route: `<domain/route>`
- [ ] Microsoft SNDS/JMRP enrollment and credential/report route: `<domain/paths>`
- [ ] Approved production benchmark profile and written capacity gates: `<artifact/reference>`

## 2. Global safety rules

- [ ] Start from a clean, synchronized `main` branch and record its commit.
- [ ] Read `AGENTS.md`, `agent/TODO.md`, `docs/PRODUCTION_READINESS.md`,
      `docs/SECURITY.md`, `docs/OPERATIONS.md`, and `docs/DNS.md` before mutation.
- [ ] Use PackWrite/Spec/Loop Engineering/Eval/RunLedger/Muzzle according to
      their installed local workflows. Store full noisy output under Muzzle.
- [ ] Use plan/apply everywhere it exists. Inspect the machine plan, then pass
      its exact hash with explicit `--apply`.
- [ ] Do not enable fixture gates in production. In particular, reject
      `KUJO_EMAIL_ALLOW_DNS_FIXTURE`, `KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE`,
      `KUJO_EMAIL_ALLOW_S3_FIXTURE`, private-network test overrides, fixture
      delivery, or custom-CA delivery modes on the public host.
- [ ] Keep all secret-bearing files regular, non-symlink, owner-only mode 0600,
      inside service-owned mode-0700 parent directories.
- [ ] Keep outbound production sending disabled until DNS, TLS, DKIM,
      suppression, reputation, and fresh external open-relay gates pass.
- [ ] Use only controlled consenting test recipients. Do not run bulk traffic or
      deliver arbitrary Internet mail during certification.
- [ ] Preserve normalized receipts, hashes, timestamps, software versions,
      provider/region identities, and evidence references. Do not retain message
      bodies or recipient secrets in routine evidence.
- [ ] If remote acceptance becomes ambiguous after DATA, quarantine; never
      retry merely to make a test pass.
- [ ] Stop immediately on open-relay acceptance, certificate mismatch, secret
      exposure, cross-tenant access, missing suppression, unsafe DNS deletion,
      or unbounded resource behavior.

## 3. Ordered certification checklist

### Gate 1 — external S3-compatible object storage

Prerequisites: selected bucket, provider endpoint, region, scoped credentials,
approved server-side encryption/versioning/lifecycle policy, and PostgreSQL test
metadata containing a dedicated certification tenant.

- [ ] Create separate mode-0600 config and credential files using
      `schemas/s3-store-config.schema.json` and
      `schemas/s3-store-credentials.schema.json`.
- [ ] Confirm the credential can access only the intended bucket/prefix and
      cannot administer unrelated account resources.
- [ ] Run production-mode readiness without fixture or private-destination gates:

```bash
./bin/kujo-email blob-store status \
  --root s3-config:/secure/kujo-email-s3.json
```

- [ ] Exercise bounded PUT, exact-hash GET, pagination/inventory, and DELETE
      through a dedicated tenant; prove that outputs expose only opaque object
      references.
- [ ] Exercise PostgreSQL-coordinated collection with a dry plan, exact plan
      hash, explicit apply, and idempotent rerun.
- [ ] Back up active S3 content to a separate filesystem CAS and restore it to a
      clean certification prefix; verify every active object by size and hash.
- [ ] Verify HTTPS peer/hostname validation, DNS pinning, redirect refusal,
      private-destination denial, bounded timeouts, and fail-closed behavior for
      revoked credentials.
- [ ] Record provider, region, endpoint hostname, bucket policy fingerprint,
      encryption/versioning/lifecycle state, object counts, byte counts,
      receipt IDs, and sanitized Muzzle run ID.

Acceptance evidence: a schema-validated, body-free live receipt under
`evidence/s3-object-store-live/`, plus raw logs retained by Muzzle. Do not
reuse `tests/s3_store_integration.sh` as live proof; that test is fixture-only.

### Gate 2 — production PostgreSQL disaster-recovery drill

Prerequisites: selected TLS-verified production-like database, separate empty
restore target, absolute trusted `psql`/`pg_dump`/`pg_restore` binaries, backup
storage, and separately stored encryption key.

- [ ] Drain every API, SMTP, webhook, scheduler service, and cluster node.
- [ ] Verify source and restore connection files, CA files, service files, and
      backup-key files are mode 0600 and non-symlink.
- [ ] Create a database backup plan with the command documented under
      “PostgreSQL database disaster recovery” in `docs/OPERATIONS.md`.
- [ ] Apply the exact plan and copy the encrypted archive, manifest, and receipt
      off-host while keeping the encryption key separate.
- [ ] Restore into an empty disposable database using the exact plan/apply
      contract. Never restore over the production database.
- [ ] Verify schema version, the expected 38-table schema-v8 inventory, row
      counts, active control identity, suppression/reputation state, and shared
      CAS references.
- [ ] Repeat with a forced stop after database commit but before completion;
      run `cluster database restore-reconcile`, inspect the plan, apply it, and
      prove no second restore or data loss.
- [ ] Restore message-body storage independently and verify active object hashes.
- [ ] Measure recovery point and recovery time; compare them with the approved
      operator objectives.

Acceptance evidence: encrypted-backup and restore receipt identifiers,
source/target provider identities, software versions, RPO/RTO measurements,
count/hash comparisons, reconciliation result, Muzzle run ID, and no secrets.

### Gate 3 — public Linux host and production TLS

Prerequisites: stable public address, unproxied SMTP reachability, firewall
policy, hostname, certificates, non-root `kujo-email` account, durable state,
PostgreSQL/S3 connectivity, and current ClamAV signatures.

- [ ] Install the five hardened units from `ops/systemd/` and preserve their
      explicit service account, capability, filesystem, and working-directory
      restrictions.
- [ ] Confirm SMTP inbound on 25, authenticated submission on 587 and/or 465,
      HTTPS on 443, outbound TCP/25, and required database/object-store egress.
- [ ] Deny every other unneeded inbound port.
- [ ] Start services with the externally supervised no-deadline Kujo scheduler;
      confirm the normal Kujo scheduler still retains its 120-second default.
- [ ] Run `host check`, `kujo doctor email --deep --json`, certificate hostname
      validation, TLS 1.2+ negotiation, certificate reload, service restart,
      reboot recovery, disk/resource-limit checks, and clock-sanity checks.
- [ ] Run the ClamAV live certification on the actual host with signatures less
      than 48 hours old and verify clean/EICAR results in both Kujo runtimes.
- [ ] Confirm logs, traces, unit status, and diagnostic JSON contain no secret
      material or message bodies.

Acceptance evidence: host identity, OS/kernel/Kujo/Email commit, unit hardening
facts, bound ports, TLS facts/fingerprint, certificate expiry, restart/reboot
receipt, ClamAV signature facts, Doctor JSON, and Muzzle run IDs. The local
Colima receipt in `evidence/systemd-live/` does not satisfy this gate.

### Gate 4 — public DNS and provider-controlled PTR/rDNS

Prerequisites: authoritative DNS token scoped to the exact zone and a separate
infrastructure-provider path for PTR.

- [ ] Initialize the real domain and inspect the provider-neutral desired state.
- [ ] Generate a live DNS plan. Resolve every `blocked` action and review every
      create/update/delete; keep active MX/auth/DKIM deletion disabled unless a
      separately approved migration requires it.
- [ ] For Cloudflare, use the mode-0600 token file and exact workflow in
      `docs/DNS.md`; ensure mail-host A/AAAA records are DNS-only, never proxied.
- [ ] Apply using `KUJO_EMAIL_ENABLE_DNS_APPLY=1`, the exact plan hash, and
      explicit `--apply`. Preserve partial/ambiguous receipts and re-plan rather
      than blindly replaying a failed mutation.
- [ ] Configure PTR through the infrastructure provider, not the DNS adapter.
- [ ] Verify forward-confirmed reverse DNS: public IP -> PTR mail hostname -> the
      same public IP, plus EHLO identity alignment.
- [ ] Wait for authoritative and recursive propagation, then run:

```bash
./bin/kujo-email dns verify --domain <domain> --selector <selector>
./bin/kujo-email host check --domain <domain> --port 465
kujo doctor email --deep --json
```

- [ ] Retain before/after record sets, plan/apply hashes, provider request
      hashes, propagation observations, PTR evidence, and Doctor reason codes.

Acceptance evidence: exact live MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT,
A/AAAA and PTR observations with timestamps and resolvers. DNS presence alone
does not prove authentication or TLS behavior.

### Gate 5 — independently signed open-relay receipt

Prerequisites: public SMTP listener, fresh one-hour challenge, pinned probe
identity, and a separately administered Internet host with a public source IP.

- [ ] Follow the `host relay-key-add` and `host relay-challenge` plan/apply
      workflow in `docs/OPERATIONS.md`.
- [ ] From the independent host, run `tools/open_relay_probe.kujo` against the
      public listener using nine fresh sessions. The probe must stop at RCPT and
      never issue DATA.
- [ ] Verify that every unauthorized scenario is rejected.
- [ ] Import the signed receipt with `host relay-verify`, first read-only and
      then with explicit apply.
- [ ] Confirm source IP, tenant, domain, host, port, probe identity, signature,
      challenge, observation time, and validity window are exactly bound.
- [ ] Confirm tampered, replayed, expired, private-source, revoked-key, and any
      relay-accepted receipt fails closed.
- [ ] Run `host relay-status` and Doctor; verify they expose receipt ID/expiry
      without nonce, signature, private key, or message content.

Acceptance evidence: fresh schema-valid `dev.kujolang.email.open-relay-receipt`
artifact, all nine negative results, verification receipt, Doctor reference,
and external probe host/source identity. Readiness expires after 24 hours.

### Gate 6 — live authentication and transport proof

Prerequisites: Gates 3–5 complete and a controlled receiving mailbox or
independent verifier.

- [ ] SPF authorizes the exact direct source IP and configured relays without
      conflicting records or more than ten DNS-causing terms.
- [ ] DKIM signs with the active selector; an independent verifier validates the
      body hash, signature, key strength, and signing-domain alignment.
- [ ] DMARC passes through aligned DKIM and/or SPF under the configured policy;
      aggregate reporting authorization is valid.
- [ ] MTA-STS TXT and HTTPS policy are live, certificate-valid, cacheable, and
      consistent with the actual MX set.
- [ ] TLS-RPT TXT is live and a controlled report is accepted and normalized.
- [ ] Submission and inbound endpoints negotiate only approved TLS versions,
      validate certificate hostname/chain, and reject downgrade/mismatch cases.
- [ ] Run Doctor repeatedly from fresh observations until every applicable
      authentication reason code passes. Do not replace missing evidence with a
      manual readiness flag.

Acceptance evidence: raw external observations stored privately, normalized
body-free receipts, independent DKIM result, DMARC alignment facts, fetched
MTA-STS policy, TLS-RPT event, TLS transcript facts, and Doctor JSON.

### Gate 7 — controlled direct delivery and relay fallback

Prerequisites: Gates 3–6, a verified public IP pool, owner-only relay credential
file, consented test recipients, healthy suppression/reputation state, and no
warmup-policy bypass.

- [ ] Create and verify a transactional IP pool for the exact public source IP.
- [ ] Configure the authenticated relay via plan/apply; confirm outputs expose
      only its opaque credential reference.
- [ ] Submit one transactional message with a stable idempotency key, inspect
      route/pool/reputation/DKIM plans, lease it, and perform explicit direct
      delivery with `KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1` and `--apply`.
- [ ] Confirm source binding, MX ordering, verified STARTTLS, DKIM on wire,
      remote SMTP response, durable attempt, and complete body-free trace.
- [ ] Simulate only a safe pre-DATA direct failure and authorize
      `direct_then_relay`; prove authenticated STARTTLS relay fallback occurs
      exactly once and is recorded.
- [ ] Prove a permanent 5xx does not fall back and an ambiguous post-DATA
      result quarantines rather than retries.
- [ ] Confirm remote SMTP `250` is reported as `remote_accepted`, never as inbox
      placement.
- [ ] Repeat at very low warmup-controlled volume for each approved destination
      group; stop on authentication, complaint, bounce, or reputation failure.

Acceptance evidence: message/attempt/route/pool/trace IDs, source/destination
group, normalized SMTP/TLS facts, relay fallback reason, duplicate count zero,
and no body or credentials.

### Gate 8 — public inbound SMTP, unsubscribe, and signed webhook flows

Prerequisites: public endpoints, controlled sender/recipient, current scanner,
HTTPS-only webhook destination, scoped signing secrets, and destination policy.

- [ ] Receive a controlled Internet message; prove bounded SMTP, SPF/DKIM/DMARC,
      MIME inspection, ClamAV scan, recipient routing, private raw-evidence
      reference, and body-free event/trace.
- [ ] Repeat hostile boundary cases at low volume: oversized message/header,
      malformed MIME, slow client, suspicious filename, and scanner outage.
      Confirm reject/quarantine without unbounded CPU, memory, disk, or session.
- [ ] Submit a typed marketing message and independently inspect automatic
      `List-Unsubscribe` HTTPS and `List-Unsubscribe-Post` one-click headers.
- [ ] POST the one-click action twice; prove idempotent suppression, event,
      trace, and immediate rejection of a later send before queue insertion.
- [ ] Configure a signed webhook, deliver one inbound event, verify timestamp,
      signature, replay protection, idempotency, retry/dead-letter behavior,
      timeout/response caps, redirect refusal, and DNS-rebinding/private-network
      denial.
- [ ] Confirm ordinary send credentials cannot remove suppression or administer
      webhook/DNS/key state.

Acceptance evidence: inbound/auth/scan/routing facts, unsubscribe headers and
two-request idempotency result, suppression evidence, signed webhook receipt,
replay/SSRF negatives, resource maxima, and no normal-output message body.

### Gate 9 — real provider-feedback enrollment and ingestion

Prerequisites: enrolled and domain-verified Google Postmaster, Yahoo CFL,
Microsoft SNDS/JMRP accounts; isolated credentials; dedicated report routes.

- [ ] Add Google Postmaster with a mode-0600 token file, run a live bounded sync
      using `KUJO_EMAIL_ENABLE_PROVIDER_LIVE=1`, and record freshness/completeness.
- [ ] Configure Yahoo CFL report recipient through plan/apply; ingest an
      authentic enrolled ARF report and prove complaint -> suppression ->
      Reputation Guard effects.
- [ ] Configure Microsoft JMRP using only the exact identities observed from the
      enrolled route; ingest an authentic signed report and prove the same
      effects.
- [ ] Add Microsoft SNDS using a mode-0600 portal access-URL file. Because v1
      deliberately fails closed on unknown live formats, retain the raw private
      artifact and normalized operator-export evidence; do not scrape portals.
- [ ] Verify unavailable/stale provider services do not stop SMTP and cannot
      relax stricter local reputation policy.
- [ ] Verify cross-provider/domain/tenant reports, forged DKIM, mismatched
      recipients, replays, stale reports, and oversized responses fail closed.
- [ ] Confirm every provider signal carries source, freshness, raw evidence
      reference, normalized reason code, and deterministic destination-scoped
      Guard decision.

Acceptance evidence: enrollment identifiers, live sync/report timestamps,
normalized observations, complaint/suppression/reputation event IDs, freshness,
negative-security results, and no provider credentials or recipient content.

### Gate 10 — production-host soak and capacity certification

Prerequisites: all earlier gates, an approved test window, consenting traffic
targets or safe sinks, monitoring, rollback authority, and capacity thresholds
written before execution.

- [ ] Define the selected hardware/provider profile, concurrency, message sizes,
      destination mix, duration, failure injection, success thresholds, and stop
      thresholds before running traffic.
- [ ] Profile and optimize the current single-node HTTPS bottleneck before any
      medium-volume claim. The retained local result is only 0.130 accepted
      messages/s with 68,616.592 ms p95 at concurrency four.
- [ ] Measure API/SMTP connections and messages per second, enqueue/dequeue
      latency, DKIM throughput, webhook throughput, queue age, retry behavior,
      provider/destination response distribution, memory per connection,
      streaming-memory ceiling, CPU, disk growth, database contention, S3/DNS
      behavior, and trace/event overhead.
- [ ] Run multiple PostgreSQL API/submission nodes and multiple outbound workers;
      prove safe leases, exact shared capacity, zero duplicate attempts, config
      convergence, node drain, rolling upgrade, and recovery from killed nodes.
- [ ] Inject database, object-store, DNS, relay, webhook, scanner, process, and
      network failures within the approved boundary; verify backpressure,
      quarantine, recovery, and bounded resource use.
- [ ] Soak through the approved interval while Watchdog monitors queue health,
      repeated failures, reputation changes, resource ceilings, and stale nodes.
- [ ] Compare measured results with the predeclared gates. A failure means the
      capacity claim remains incomplete; do not lower thresholds after the run
      without recording a new reviewed profile version.

Acceptance evidence: schema-valid performance report, hardware/runtime/config
identity, percentiles, rates, errors, resource maxima, duplicate count, failure
and recovery timelines, Watchdog/Eval/RunLedger/Muzzle references, and raw logs
outside active agent context.

## 4. Final readiness and repository closeout

- [ ] Run the complete repository verification and all focused live Eval suites.
- [ ] Run `kujo doctor email --deep --json` from fresh external observations.
- [ ] Confirm no readiness state was manually forced and no fixture gate is set.
- [ ] Confirm open-relay evidence is fresh, DKIM key is active and verified,
      suppression/complaint/unsubscribe are enabled, provider evidence freshness
      is visible, and warmup limits remain conservative.
- [ ] Review all evidence for secrets, addresses/content beyond policy, absolute
      private paths, unstable timestamps, and unsupported claims.
- [ ] Update `agent/TODO.md` one item at a time only after its named evidence is
      committed and independently validated.
- [ ] Update `docs/PRODUCTION_READINESS.md`, `docs/TRACEABILITY.md`,
      `docs/IMPLEMENTATION_REPORT.md`, `evidence/INDEX.md`, and this handoff.
- [ ] Validate PackWrite and Spec, run the configured Loop Engineering workflow,
      and require every local gate to pass.
- [ ] Finish RunLedger with exact commit/evidence references. Do not invent token
      or duration data.
- [ ] Commit in small meaningful commits, push, and verify both `email` and any
      changed `kujo` repository are clean and synchronized.
- [ ] Label any failed or unavailable external gate incomplete. Do not claim HA,
      production capacity, public safety, provider compliance, or production
      readiness without matching evidence.

Expected final state is normally `WARMING`, then `READY` only after the warmup
and Reputation Guard criteria actually permit it. `remote_accepted` remains the
strongest SMTP-delivery fact; inbox placement is never claimed.

## 5. Copyable next-agent kickoff

```text
Continue Kujo Email v1 production certification from
agent/PRODUCTION_CERTIFICATION_HANDOFF.md. Read AGENTS.md and every prerequisite
document named there. Inspect current Git/external state before relying on the
handoff. Work through exactly one unchecked gate at a time using the installed
PackWrite, Spec, Loop Engineering, Eval, RunLedger, Muzzle and relevant Kujo
workflows. Use plan/apply, preserve secret-free machine evidence, and fail
closed. Never enable fixture gates on the public host, never expose credentials
in chat/CLI/logs, never send to non-consenting recipients, and never mark a gate
complete from configuration alone. Stop and request the exact missing operator
authority before any billable deployment, DNS mutation, public exposure, or
provider enrollment not already authorized. Update agent/TODO.md and the
evidence index only after the gate is externally proven, then commit and push.
```

## 6. Canonical references

- `agent/TODO.md` — authoritative remaining checklist.
- `agent/HANDOFF.md` — concise repository status.
- `docs/PRODUCTION_READINESS.md` — current claim boundary.
- `docs/OPERATIONS.md` — exact operational commands and safety contracts.
- `docs/DNS.md` — DNS provider-neutral and Cloudflare plan/apply workflow.
- `docs/SECURITY.md` — security and abuse threat-model boundaries.
- `docs/PERFORMANCE_PLAN.md` — current measured baseline and missing profiles.
- `docs/PROVIDER_FEEDBACK_2026-09-04.md` — provider trust/source analysis.
- `docs/TRACEABILITY.md` — requirement-to-code/test/evidence mapping.
- `evidence/INDEX.md` — retained evidence catalog.
- `.loop-engineering/loop.yml` — bounded implementation/verification workflow.
