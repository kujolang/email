# Operations guide

Use local mode only:

```bash
export KUJO_EMAIL_STATE_DIR=.email
export KUJO_EMAIL_NOW=2026-08-31T00:00:00Z
./bin/kujo-email init example.com
./bin/kujo-email dns plan --domain example.com
./bin/kujo-email dns verify --domain example.com --selector k1
./bin/kujo-email host check --domain example.com --port 465
kujo doctor email --deep --json
./bin/kujo-email credential create --name local-api --scopes email:send:transactional,email:message:read-own --secret-output-file .email/local-api.secret --apply
./bin/kujo-email server start --host 127.0.0.1 --port 8082
```

`dns verify` performs bounded MX/SPF/DKIM/DMARC/MTA-STS/TLS-RPT lookups and only promotes the stored gates when the required records match the configured host. `host check` performs mandatory hostname/certificate verification and only promotes TLS readiness after a TLS 1.2+ handshake with a certificate fingerprint. Doctor remains DNS_PENDING/SECURITY_FAILED/AUTH_INCOMPLETE while any required observation is missing. `queue deliver-fixture` is denied unless `KUJO_EMAIL_ALLOW_FIXTURE_DELIVERY=1` and the destination is loopback; it exists only for deterministic interoperability evidence. Live direct and relay workers remain disabled by default and require a fresh signed external open-relay receipt in addition to their other readiness gates.

Keep `KUJO_EMAIL_STATE_DIR` in a dedicated service-owned directory under a
trusted parent. Local initialization restricts the directory to mode 0700
and the CLI launcher creates files with a restrictive umask. Startup rejects
group- or world-writable state directories and symbolic links at the state
directory and SQLite file paths. For an existing permissive install, stop
the service before the upgrade and review permissions on historical copies
of the database and its journals.

Evaluate SPF authorization as a read-only machine contract:

```bash
./bin/kujo-email auth spf-evaluate \
  --domain example.com --client-ip 192.0.2.10 \
  --sender sender@example.com --helo client.example.net \
  --receiver mail.example.com --now-epoch 1788480000
```

The live evaluator uses bounded Kujo A/AAAA/MX/TXT/PTR lookups and IPv4/IPv6 CIDR
matching. It evaluates recursive include and redirect terms, `a`, `mx`, `exists`,
discouraged `ptr`, `ip4`, `ip6`, qualifiers, every RFC 7208 macro transform and
the `exp` modifier. `%{p}` is forward-confirmed and capped at ten PTR names.
Global limits cover ten DNS-causing terms, two void queries, ten recursion
levels, ten MX/PTR hosts and 128 trace facts. Fixture replay
requires `KUJO_EMAIL_ALLOW_DNS_FIXTURE=1` and a regular JSON file no larger than
1 MiB. Output uses `dev.kujolang.email.spf-evaluation.v1`; it reports pass, fail,
softfail, neutral, none, temperror or permerror with exact reason and evidence
codes. Publisher explanations are marked `publisher`, capped at 512 ASCII bytes,
and never decide local SMTP policy. SMTP inbound applies this policy before
RCPT/DATA; live public authorization evidence remains a release gate.

The bounded concurrent SMTP services are separately gated and still report
`production_ready: false`. A bounded fixture run can collect per-connection
results, while an unbounded supervised run must leave result collection off:

```bash
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 ./bin/kujo-email server smtp-inbound-service \
  --host 127.0.0.1 --port 2525 --smtp-host mail.example.com \
  --max-concurrency 32 --max-connections-per-ip 8 \
  --max-connections-per-minute 60 --max-session-seconds 300 \
  --certificate-path .email/tls/certificate.pem \
  --private-key-path .email/tls/private-key.pem
```

Use `smtp-submission-service` for authenticated submission. `--max-connections
0` runs until the external service supervisor stops the process;
`--collect-results` is rejected for that unbounded mode. Each worker owns a
SQLite/WAL connection, connection leases expire after the configured session
ceiling, and socket-derived peer IPs drive active/rate admission. The current
service streams raw-octet DATA into a bounded mode-0600 private spool before
no-overwrite publication. Post-receive MIME handling uses fixed-memory
file-range identity/Base64/quoted-printable decoding, caps encoded lines and
decoded output, and strictly converts registered text charsets to UTF-8 while
persisting separate raw/normalized hashes, classes, policy and reason codes.
Malformed transfer or charset data, NUL and UTF-8 expansion beyond policy are
rejected; executables, archives, opaque application content, embedded messages,
unknown charsets and attachments are quarantined until a configured scanner clears them. The
inspection prefix and decoded body are never persisted. Certificate/key files
are reloaded for every accepted connection; use
atomic same-filesystem replacement and expect a fail-closed rejection during
any transient mismatch. The service still has no live public-listener proof, so
it must not
be exposed as a production MTA.

Header handling is a separate bounded contract: RFC 2047 encoded words and
RFC 2231 filename parameters use Kujo's strict no-replacement charset decoder.
Continued parameters are reconstructed by numeric index, decoded filenames are
checked again for traversal/control characters, and duplicate, gapped,
ambiguous or malformed encodings fail closed. Legacy-charset text bodies use
the same strict no-replacement policy through a fixed-memory file-range
converter; only normalized size/hash facts are retained.

Run a locally supervised ClamAV daemon with current official signatures and
explicit `StreamMaxLength`, `MaxScanSize`, `MaxFileSize`, archive-recursion,
file-count, and scan-time ceilings that cover the 26,214,400-byte Email input
limit without becoming unbounded. The TCP protocol has no authentication, so
Kujo Email refuses every non-loopback scanner destination. Enable the adapter
explicitly:

```bash
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 ./bin/kujo-email server smtp-inbound-service \
  --host 0.0.0.0 --port 25 --smtp-host mail.example.com \
  --certificate-path .email/tls/certificate.pem \
  --private-key-path .email/tls/private-key.pem \
  --malware-scanner clamd --clamd-host 127.0.0.1 --clamd-port 3310 \
  --malware-timeout-ms 10000
```

The adapter streams the private raw message with ClamAV's `zINSTREAM` command
in at most 64 KiB frames, caps replies at 4 KiB, accepts only exact `OK` or
bounded `FOUND` results, and never returns a message body or local path.
Unavailable, timed-out, oversized, or malformed scanner responses fail closed
to quarantine. A clean result releases content only when the MIME policy has no
independent quarantine reason. Keep `clamd` signature freshness, resource
usage, and restart behavior under the external service supervisor.

The repository supplies bounded example profiles at
`ops/clamav/clamd.conf.example` and `ops/clamav/freshclam.conf.example`.
After installing ClamAV through the deployment platform, run the independent
certification with absolute executable and database paths:

```bash
KUJO_EMAIL_CLAMD_BIN=/opt/clamav/sbin/clamd \
KUJO_EMAIL_CLAMSCAN_BIN=/opt/clamav/bin/clamscan \
KUJO_EMAIL_SIGTOOL_BIN=/opt/clamav/bin/sigtool \
KUJO_EMAIL_CLAMAV_DATABASE_DIR=/var/lib/clamav \
KUJO_EMAIL_CLAMAV_EVIDENCE_OUTPUT=evidence/clamav-live/certification.json \
bash tests/clamav_live_interop.sh
```

The gate verifies ClamAV's embedded signatures for `main.cvd`, `daily.cvd` and
`bytecode.cvd`, rejects a daily database older than 48 hours, starts a
loopback-only daemon with the production ceilings, and proves clean/EICAR
results in both Kujo runtimes. The receipt contains hashes and normalized
facts only. Keep downloaded databases, daemon logs and message fixtures out of
source control. Repeat the gate on the actual Linux deployment host after
signature updates and before production activation.

The native HTTPS API is also separately gated. It uses the same handlers as the
loopback development server, but owns TLS termination and may bind a public
interface:

```bash
KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 ./bin/kujo-email server https-service \
  --host 0.0.0.0 --port 443 --max-concurrency 32 \
  --max-connections-per-ip 8 --max-connections-per-minute 120 \
  --max-session-seconds 60 --read-timeout-ms 30000 \
  --write-timeout-ms 30000 \
  --certificate-path .email/tls/certificate.pem \
  --private-key-path .email/tls/private-key.pem \
  --mta-sts-domain example.com
```

An unbounded service uses `--max-connections 0` and must omit
`--collect-results`. Finite evidence runs may collect body-free connection
summaries. The parser accepts only one bounded HTTP/1.1 request per connection,
requires a single valid `Content-Length` for POST/PUT, rejects transfer coding,
duplicate headers, obs-fold and pipelining, caps headers at 32 KiB, ordinary
bodies at 8 MiB and raw uploads at 20 MiB. Upload authorization runs before
body intake. TLS 1.0/1.1 are refused; certificate/key files are reloaded per
connection. Per-IP leases and minute slots are durable, and expired leases from
a killed process are reclaimed deterministically on the next admission.

Use the same plan/apply control with an HTTPS service identifier such as
`https:0.0.0.0:443`. Plans and receipts use
`dev.kujolang.email.https-service-control.v1`. Capability-level HTTPS evidence
is complete, but public deployment and live MTA-STS fetch evidence are still
required before production readiness can pass.

The outbound scheduler is separately gated and remains a single-node profile:

```bash
KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 ./bin/kujo-email server scheduler-service \
  --name outbound --route-mode direct-then-relay --relay emergency-relay \
  --max-concurrency 4 --max-messages 0 --max-restarts 3 \
  --max-idle-polls 0 --poll-interval-ms 250 --lease-seconds 300

./bin/kujo-email server control status --service-id scheduler:outbound
./bin/kujo-email server control pause --service-id scheduler:outbound \
  --reason "provider incident" --apply
./bin/kujo-email server control resume --service-id scheduler:outbound \
  --reason "provider recovered" --apply
```

`--max-messages 0` and `--max-idle-polls 0` are intentionally unbounded and
require an external deployment supervisor. Each child is launched in Kujo
untrusted mode with only filesystem read/write, environment read, network
client, database, and clock capabilities. A positive message budget starts at
most `min(max_messages, max_concurrency)` workers, each with a positive quota.
The receipt retains the configured concurrency ceiling; its worker array lists
only active workers. Direct worker invocation is denied.
A child that fails before publishing its first heartbeat adds no processed
messages. The supervisor's `RESTARTING` heartbeat retains cumulative progress
for status reporting; it is not counted again as new child progress.
Private destinations are denied by default; `KUJO_EMAIL_ALLOW_SCHEDULER_PRIVATE_FIXTURE=1`
is only valid with a fixed fixture epoch, cannot be combined with live delivery,
and must never be set in production. Status and service receipts conform to
`schemas/scheduler-service.schema.json`, `schemas/scheduler-worker.schema.json`,
and `schemas/scheduler-service-control.schema.json`.

Drain an unbounded service before a rolling upgrade. The plan is read-only and
deterministic; `--apply` persists `DRAINING`, stops new accepts, lets active
sessions finish and causes all workers to exit. Resume must be explicit.

```bash
./bin/kujo-email server control drain \
  --service-id inbound:127.0.0.1:25 --reason "rolling upgrade"
./bin/kujo-email server control drain \
  --service-id inbound:127.0.0.1:25 --reason "rolling upgrade" --apply
./bin/kujo-email server control status \
  --service-id inbound:127.0.0.1:25
./bin/kujo-email server control resume \
  --service-id inbound:127.0.0.1:25 --reason "upgrade complete" --apply
```

Inspect old unreferenced SMTP spool files without changing state, then quarantine
only the reviewed plan. The minimum age cannot be lower than one hour and defaults
to one day. Referenced message evidence and younger active spools are retained.

```bash
./bin/kujo-email server spool-recover --now-epoch 1788220800 \
  --min-age-seconds 86400
./bin/kujo-email server spool-recover --now-epoch 1788220800 \
  --min-age-seconds 86400 --apply
```

Apply atomically renames eligible files into `.email/smtp-spool/quarantine`,
keeps mode 0600, and records size, SHA-256, reason code and evidence identifier.
A process kill after rename but before database completion leaves a `PLANNED`
record; the next plan reports the reconciliation without mutation and the next
apply completes it. A symlink, unsafe mode, path conflict, missing file or more
than 10,000 directory entries blocks the whole operation.

Collect retained outbound content only through an exact plan/apply boundary.
Terminal message blobs, generated MIME bodies and immutable SMTP wire files
default to 30 days; expired available uploads use the same terminal window and
unreferenced crash artifacts, including HTTP upload spools, default to a one-day grace.

The same command covers referenced inbound SMTP raw messages, normalized DSN/ARF,
DMARC failure and aggregate reports, TLS-RPT, and provider observations. Fresh
provider observations are retained even when their files are old. After the
configured retention period, the exact-hash apply removes raw content, clears
the corresponding private database path and preserves normalized rows, evidence
references, hashes and deletion receipts. Review the machine plan before apply:

```bash
plan="$(./bin/kujo-email artifact collect --now-epoch 1788393600 \
  --terminal-retention-seconds 2592000 --orphan-grace-seconds 86400 \
  --max-delete 100)"
plan_hash="$(printf '%s' "${plan}" | jq -r '.data.plan_hash')"
./bin/kujo-email artifact collect --now-epoch 1788393600 \
  --terminal-retention-seconds 2592000 --orphan-grace-seconds 86400 \
  --max-delete 100 --plan-hash "${plan_hash}" --apply
```
Active queue content is never eligible. Apply requires the exact plan hash,
revalidates mode, size and SHA-256 immediately before deletion, and preserves
body-free hashes, events and trace facts.

```bash
plan="$(./bin/kujo-email artifact collect --now-epoch 1788220800)"
plan_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${plan}")"
./bin/kujo-email artifact collect --now-epoch 1788220800 \
  --plan-hash "${plan_hash}" --apply
```

The command scans only five mode-0700 state directories and accepts only the
expected mode-0600 file suffix for each artifact class. Symlinks, unexpected
names, modes, sizes, reference conflicts or more than 10,000 entries per
directory fail closed. Each run selects at most `--max-delete` files (100 by
default, 1,000 maximum), emits no filesystem paths or content, and records a
durable deletion receipt. If a process stops after unlink but before its
database update, the next read-only plan emits `RECONCILE`; explicit apply
finishes the metadata transition without deleting anything else.

Provision an external relay probe key and issue a bounded challenge using plan/apply:

```bash
./bin/kujo-email host relay-key-add --probe-id probe-east-1 \
  --public-key-file probe-public.pem
./bin/kujo-email host relay-key-add --probe-id probe-east-1 \
  --public-key-file probe-public.pem --apply
./bin/kujo-email host relay-challenge --domain example.com \
  --probe-id probe-east-1 --idempotency-key relay-check-20260901 \
  --now-epoch 1788220800 --apply > relay-challenge.json
```

Run `tools/open_relay_probe.kujo` from a separately administered Internet host.
Its private key must be a regular mode-0600 file. The probe opens a fresh SMTP
connection for each of nine bypass scenarios, stops at `RCPT TO`, never issues
`DATA`, and emits one canonical RSA-SHA256 receipt. Supply the probe's actual
public source address; the pinned probe identity is the trust boundary.

```bash
KUJO_EMAIL_RELAY_CHALLENGE_FILE=relay-challenge.json \
KUJO_EMAIL_RELAY_PRIVATE_KEY_FILE=probe-private.pem \
KUJO_EMAIL_RELAY_PROBE_ID=probe-east-1 \
KUJO_EMAIL_RELAY_SOURCE_IP=203.0.113.10 \
KUJO_EMAIL_RELAY_OBSERVED_AT=1788220900 \
KUJO_EMAIL_RELAY_VALID_UNTIL=1788307200 \
kujo run tools/open_relay_probe.kujo > relay-receipt.json

./bin/kujo-email host relay-verify --domain example.com \
  --receipt-file relay-receipt.json --now-epoch 1788221000
./bin/kujo-email host relay-verify --domain example.com \
  --receipt-file relay-receipt.json --now-epoch 1788221000 --apply
./bin/kujo-email host relay-status --domain example.com \
  --now-epoch 1788221000
```

Challenge lifetime is at most one hour and receipt readiness at most 24 hours.
Any accepted scenario, local/private observer address, signature/key mismatch,
expired evidence, replay conflict, tenant/domain mismatch, extra field, or
missing private evidence fails closed. Doctor is read-only and reports the
receipt identifier and expiry, never the challenge nonce, signature, or key.

DKIM rotation is `key rotate` -> publish returned TXT plan -> `key verify` -> `key activate` -> grace window -> `key retire --audit-reason ...`. Never remove the old DNS selector before the grace key is explicitly retired. `--fixture-record` is rejected unless `KUJO_EMAIL_ALLOW_DNS_FIXTURE=1`; never set that variable in production.

Credential creation is plan-only until `--apply`; choose a private output path outside version control and ingest the one-time value into a secret manager. Revoke credentials with an audit reason. The built-in HTTP server refuses non-loopback hosts and cleartext Internet exposure. A production deployment must add a separately verified TLS reverse proxy, request/concurrency controls and trusted proxy policy; those gates are not yet complete.

Large attachments use `PUT /v1/blobs` through one of the maintained SDKs. Give
application credentials `email:blob:write` separately from send scopes. The
SDK must stream a regular 1..20 MiB file/Blob with a stable idempotency key,
then place only the returned `upload_id` in the message attachment. Available
uploads expire after one hour and are consumed by one stable submission;
reusing the same upload for a different submission fails closed. Never Base64
large attachments into the JSON request and never delete files directly from
`http-upload-spool`; use `artifact collect` after the configured grace.

Webhook creation is also plan/apply and writes its signing secret to a private file:

```bash
./bin/kujo-email webhook add --tenant default --name inbound-app \
  --url https://app.example.net/email/inbound \
  --events email.inbound_parsed,email.bounced \
  --secret-output-file .email/inbound-app.secret
./bin/kujo-email webhook add --tenant default --name inbound-app \
  --url https://app.example.net/email/inbound \
  --events email.inbound_parsed,email.bounced \
  --secret-output-file .email/inbound-app.secret --apply
./bin/kujo-email webhook deliveries --tenant default
./bin/kujo-email webhook deliver --tenant default --id em_whd_... \
  --worker webhook-worker-1 --now-epoch 1788134400
KUJO_EMAIL_ENABLE_WEBHOOK_SERVICE=1 ./bin/kujo-email server webhook-service \
  --name dispatcher --max-deliveries 0 --max-concurrency 8 \
  --max-idle-polls 0 --poll-interval-ms 250 --lease-seconds 60 \
  --child-timeout-ms 30000 --max-consecutive-failures 8
./bin/kujo-email server control status --service-id webhook:dispatcher

# Create a NEXT key without overwriting an existing path, then overlap safely.
./bin/kujo-email webhook key-rotate --id em_wh_... \
  --secret-output-file .email/inbound-app-next.secret --apply
./bin/kujo-email webhook key-activate --id em_wh_... --key-id em_sign_... \
  --now-epoch 1788134400 --grace-until-epoch 1788220800 --apply
./bin/kujo-email webhook key-retire --id em_wh_... --key-id em_sign_old_... \
  --now-epoch 1788220800 --audit-reason 'receiver rollout verified' --apply

# One-click uses the same managed lifecycle and binds each accepted link to a key.
./bin/kujo-email unsubscribe configure --base-url https://mail.example.com --apply
./bin/kujo-email unsubscribe key-rotate \
  --secret-output-file .email/unsubscribe-next.secret --apply
./bin/kujo-email unsubscribe key-activate --key-id em_sign_... \
  --now-epoch 1788134400 --apply
```

The receiver selects `X-Kujo-Webhook-Key-Id` and verifies
`X-Kujo-Webhook-Signature` as HMAC-SHA256 over
`v1\n<timestamp>\n<delivery-id>\n<SHA-256(body)>`, rejects stale timestamps and
deduplicates `Idempotency-Key`. During grace it also verifies
`X-Kujo-Webhook-Signature-Previous` with
`X-Kujo-Webhook-Previous-Key-Id`; deploy receiver support before activation.
A 2xx response completes delivery; 408, 425,
429, 5xx and transport failures use bounded deterministic retry, while other
statuses enter `DEAD_LETTER`. Redirects are never followed. Production
destinations must be HTTPS and cannot resolve to private/link-local addresses.
The `KUJO_EMAIL_ALLOW_INSECURE_WEBHOOK_FIXTURE=1` loopback mode is test-only.
Production should use the hardened `kujo-email-webhook.service` unit. Pause and
drain are explicit plan/apply control operations. Delivery is at least once:
receivers must deduplicate the stable `Idempotency-Key`, including when a worker
dies after the receiver observes a request but before the local outcome commits.

Ingest a DMARC aggregate XML, gzip or exact single-file ZIP report through the
bounded local evidence path:

```bash
./bin/kujo-email feedback ingest-dmarc --tenant default --file report.xml
./bin/kujo-email feedback ingest-dmarc --tenant default --file report.xml.gz
./bin/kujo-email feedback ingest-dmarc --tenant default --file report.zip
./bin/kujo-email feedback list --tenant default
```

The report domain must belong to the tenant. Compressed input and expanded XML
are independently capped at 4 MiB. ZIP input must contain exactly one safe
regular `.xml` entry; multiple entries, directories, symlinks and traversal
names fail closed. Invalid gzip, invalid UTF-8 and expansion beyond the limit
fail before parsing or evidence persistence. Parsing remains capped at 10,000
records; DTDs, entity declarations, CDATA and unknown/numeric entities are
rejected rather than expanded. The original XML/archive is copied to a
mode-0600 evidence file while ordinary machine output exposes only hashes,
format and a safe ZIP entry name. Authenticated mailbox/provider ingestion
remains adapter work.

For a report already retained by Kujo inbound SMTP, ingest the authenticated
full MIME message instead of extracting its machine part by hand:

```bash
./bin/kujo-email feedback ingest-inbound <inbound-id> --tenant default --type dsn
./bin/kujo-email feedback ingest-inbound <inbound-id> --tenant default --type arf
./bin/kujo-email feedback ingest-inbound <inbound-id> --tenant default --type dmarc-failure
```

The source must still be `RECEIVED`, mode 0600, non-symlinked and match its
stored size and SHA-256. DSNs require a null SMTP return path. The persisted
inbound authentication observation must contain aligned passing DMARC, DKIM or
SPF; an operator cannot inject an authentication result on this command.
Structure or authentication failure performs no feedback mutation.

Applications can submit DSN, ARF, TLS-RPT and DMARC artifacts through the same
canonical transaction at `POST /v1/feedback/{dsn|arf|tls-rpt|dmarc}`. Create a
credential containing only `email:feedback:ingest`; do not reuse ordinary send
credentials. The JSON request contains `artifact_base64`, `format` (`text`,
`json`, `xml`, `gzip` or `zip` as appropriate), and optional
`observed_epoch`. The credential fixes the tenant and request-supplied tenant
fields are rejected. Encoded and decoded input are independently bounded,
ordinary responses are raw-free, replay is intrinsic to the normalized report
identity, and original evidence is stored at mode 0600. The built-in server is
still loopback-only; provider callbacks require a separately verified public
TLS and provider-origin authentication adapter.

Evaluate only immutable observed signals for a bounded destination/message-kind
window. This is plan-only until `--apply` is explicit:

```bash
./bin/kujo-email reputation evaluate-observed --tenant default \
  --domain example.com --destination google --kind transactional \
  --since-epoch 1788134400 --until-epoch 1788220800
./bin/kujo-email reputation evaluate-observed --tenant default \
  --domain example.com --destination google --kind transactional \
  --since-epoch 1788134400 --until-epoch 1788220800 --apply
```

Windows use half-open `[since, until)` epoch bounds, are capped at 31 days and
return at most 100 ordered evidence facts
plus an explicit truncation flag. Scoped snapshots do not overwrite global
domain state. Queue leasing applies the newest snapshot whose destination and
message-kind scope matches the message. Permanent DSNs, ARF complaints and
delivery results are deduplicated by immutable source identity. DMARC failures
are admitted only when both DKIM and SPF failed and the source IP belongs to an
active tenant IP pool.

Inspect transport selection without sending:

```bash
./bin/kujo-email route plan --message-id em_msg_... \
  --destination customer.example --mode direct --source-ip 192.0.2.10
./bin/kujo-email route plan --message-id em_msg_... \
  --destination customer.example --mode direct_then_relay \
  --source-ip 192.0.2.10 --relay-host relay.example.net --relay-port 587 \
  --relay-credential-ref relay:primary
```

The plan orders MX targets deterministically and hashes every route choice.
Null MX terminates the route. Relay fallback is never authorized after an
ambiguous DATA outcome. This command is read-only. The underlying relay client requires verified STARTTLS and scoped
credentials, authenticates before the envelope transaction, and will not
downgrade to unauthenticated relay.

Configure Google Postmaster Tools with an owner-only JSON credential containing
exactly one `access_token` field. The token file must be a regular non-symlink
file with mode 0600 and is never returned by list, status, trace, or evidence
commands. Integration creation is deterministic plan/apply:

```bash
./bin/kujo-email provider add --provider google-postmaster \
  --domain example.com --credential-path .email/google-postmaster.json
./bin/kujo-email provider add --provider google-postmaster \
  --domain example.com --credential-path .email/google-postmaster.json --apply
KUJO_EMAIL_ENABLE_PROVIDER_LIVE=1 ./bin/kujo-email provider sync \
  --provider google-postmaster --domain example.com \
  --start-date 2026-08-01 --end-date 2026-08-31
./bin/kujo-email provider status --provider google-postmaster \
  --domain example.com
```

The client calls only the official Google Postmaster v2 API over verified HTTPS
with the read-only traffic scope,
pins DNS for each request, denies private destinations, follows no redirects,
caps responses at 2 MiB, caps pagination at 20 pages and retains at most 366
daily records. The v2 API supplies metrics rather than the retired v1
domain/IP reputation categories, so Kujo derives a versioned HIGH/MEDIUM/LOW/BAD
health class from spam, authentication, TLS and delivery-error thresholds. Raw replies are mode-0600 evidence; normal output contains only
observation identifiers, freshness, counts and normalized reputation. A fresh
BAD signal stops Google-bound delivery; LOW and MEDIUM signals lower the local
ceiling conservatively. An unavailable or stale provider API does not stop core
SMTP processing and cannot relax a stricter local Reputation Guard decision.
Fixture sync requires the explicit `KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE=1` test
gate and must never be enabled in production.

Configure provider complaint origins through deterministic plan/apply. Yahoo's
security identities are fixed from its published Sender Hub contract:

```bash
./bin/kujo-email provider reporter-add --provider yahoo-cfl \
  --domain example.com --report-recipient yahoo-feedback@example.com
./bin/kujo-email provider reporter-add --provider yahoo-cfl \
  --domain example.com --report-recipient yahoo-feedback@example.com --apply
./bin/kujo-email feedback ingest-inbound em_inbound_... --type arf \
  --provider yahoo-cfl --domain example.com
```

Microsoft's public JMRP material does not publish stable reporter origins. Pin
the exact identities observed through the enrolled route; do not copy these
placeholder values:

```bash
./bin/kujo-email provider reporter-add --provider microsoft-jmrp \
  --domain example.com --report-recipient microsoft-feedback@example.com \
  --envelope-sender reports@enrolled-origin.example \
  --from-domain enrolled-origin.example \
  --dkim-domain enrolled-origin.example
```

The apply form adds `--apply`. Ingestion additionally requires the stored raw
message to match its private hash/size receipt, the configured SMTP recipient,
the exact envelope and From identities, passing DKIM from the pinned domain,
an owned `Reported-Domain`, and the canonical message/recipient binding.

Microsoft SNDS uses a mode-0600 JSON credential containing only an
`access_url` generated in the current enrolled portal. The URL is a secret and
must not be passed as a CLI argument. The public portal does not publish its
current response schema, so v1 accepts the documented internal
`microsoft-snds-operator-export.v1` JSON boundary for offline normalization and
fails closed on unknown live formats:

```bash
./bin/kujo-email provider add --provider microsoft-snds \
  --domain example.com --credential-path .email/microsoft-snds.json
./bin/kujo-email provider add --provider microsoft-snds \
  --domain example.com --credential-path .email/microsoft-snds.json --apply
KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE=1 ./bin/kujo-email provider sync \
  --provider microsoft-snds --domain example.com \
  --source fixtures/microsoft-snds.json --observed-epoch 1788307200
```

Fresh BAD Microsoft observations quarantine only Microsoft-bound delivery;
LOW observations constrain it. Stale/unavailable SNDS data never stops core
SMTP and no provider observation can relax a stricter local decision. The
dated source and trust analysis is in
`docs/PROVIDER_FEEDBACK_2026-09-04.md`.

The v1 classification thresholds are deterministic and intentionally stricter
than a minimum acceptance posture. BAD means spam at or above 0.3%, DMARC below
80%, or permanent rejects at or above 20%. LOW means spam at or above 0.1%, any
authentication/TLS success below 95%, permanent rejects at or above 10%, or
temporary failures at or above 20%. MEDIUM means any authentication/TLS success
below 99%, permanent rejects at or above 2%, or temporary failures at or above
5%. A complete observation below those thresholds is HIGH; an incomplete day
is UNKNOWN and cannot relax local policy.

Configure an authenticated relay without passing credentials through process
arguments. Create an owner-only (`0600`) JSON file with exactly `username` and
`password`, then use plan/apply:

```bash
./bin/kujo-email relay add --name primary --host relay.example.net \
  --port 587 --server-name relay.example.net \
  --credential-file .email/relay-primary.json
./bin/kujo-email relay add --name primary --host relay.example.net \
  --port 587 --server-name relay.example.net \
  --credential-file .email/relay-primary.json --apply
./bin/kujo-email relay show --name primary
./bin/kujo-email route plan --destination customer.example \
  --mode relay --relay-config primary
```

The file must be a regular non-symlink file no larger than 8 KiB. List, show,
plan, trace, and event outputs never include its path or values. Removing a
relay requires an audit reason and deliberately leaves credential-file removal
to the operator.

Relay execution is disabled by default. Lease a message, inspect the delivery
plan, then apply only with the explicit live gate:

```bash
./bin/kujo-email queue lease --worker worker-1 \
  --now-epoch 1788180000 --lease-seconds 60
KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 ./bin/kujo-email queue deliver-relay \
  --message-id em_msg_... --worker worker-1 --now-epoch 1788180000 \
  --relay primary
KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 ./bin/kujo-email queue deliver-relay \
  --message-id em_msg_... --worker worker-1 --now-epoch 1788180000 \
  --relay primary --apply
```

Live mode refuses custom CA material. The fixture gate is loopback-only and
cannot coexist with live mode. If a worker dies after recording network
execution, `queue recover` quarantines the message rather than risking a
duplicate. Operators must inspect trace/execution evidence before any manual
resolution.

Direct delivery requires explicit source ownership. Create the pool, prove
that its address is locally bindable, and inspect its scope classification:

```bash
PUBLIC_IP=your-assigned-public-ip
./bin/kujo-email ip-pool create --name transactional --ip "$PUBLIC_IP" \
  --domain example.com --kind transactional --criticality normal --apply
./bin/kujo-email ip-pool verify --pool transactional
./bin/kujo-email ip-pool verify --pool transactional --apply
./bin/kujo-email ip-pool inspect --pool transactional
```

Documentation/test ranges, loopback, private, link-local, shared, benchmark,
mapped and reserved addresses never satisfy the live public-source gate even
if locally bindable. After leasing, `queue deliver-direct` emits a non-sending
plan unless `--apply` is present. Add `--relay primary` to authorize fallback
only after safe pre-DATA direct exhaustion:

```bash
KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 ./bin/kujo-email queue deliver-direct \
  --message-id em_msg_... --worker worker-1 --now-epoch 1788180000
KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 ./bin/kujo-email queue deliver-direct \
  --message-id em_msg_... --worker worker-1 --now-epoch 1788180000 \
  --relay primary --apply
```

The live gate additionally requires DNS, DKIM, TLS, independent open-relay and
reputation readiness. Custom CA material is fixture-only. A 5xx reply never
falls back, and an unknown response after message DATA is quarantined to avoid
duplicate delivery.

Back up the SQLite database with a SQLite-consistent snapshot, not a raw copy during writes. Inspect `migration status` before and after a drained upgrade; do not edit `schema_migrations`. The ordered runner fails closed on history gaps/names/newer versions and atomically rolls back a failed v33 upgrade. PostgreSQL metadata and shared-CAS content use separate coordinated backup contracts; retain and test both.

## Shared message-body storage

Use an absolute directory on storage mounted identically by every submission
and delivery node. Its parent must already exist. Initialization is plan/apply;
the root and object directories are exact mode 0700 and objects are mode 0600.

```bash
./bin/kujo-email blob-store init --root /srv/kujo-email/blobs
./bin/kujo-email blob-store init --root /srv/kujo-email/blobs \
  --plan-hash <returned-plan-hash> --apply
./bin/kujo-email blob-store status --root /srv/kujo-email/blobs
export KUJO_EMAIL_SHARED_BLOB_DIR=/srv/kujo-email/blobs
```

All submission surfaces then store bodies and attachments in a
tenant-partitioned SHA-256 CAS. Machine output exposes only store IDs and
`blob:sha256:` references. Operators can verify an exact known reference with
`blob-store resolve --tenant ... --ref ... --size ... --sha256 ...`; it never
returns the internal path or content. The current adapter assumes filesystem
semantics equivalent to atomic no-replace publication. PostgreSQL schema v5
maintains exact per-submission references and exposes separate cluster
lifecycle commands. Never run the local `artifact collect` command against
this store.

```bash
# Generate a terminal-reference collection plan; repeat with its exact hash.
./bin/kujo-email cluster blob collect --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem --root /srv/kujo-email/blobs \
  --now-epoch 1788600000 --retention-seconds 2592000

# Generate a consistent content-backup plan.
./bin/kujo-email cluster blob backup --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem --root /srv/kujo-email/blobs \
  --backup-root /backup/kujo-email/blobs --now-epoch 1788600000

# Generate a restore plan for a returned backup identifier.
./bin/kujo-email cluster blob restore --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem --root /srv/kujo-email/blobs \
  --backup-root /backup/kujo-email/blobs --backup-id em_cluster_blob_backup_... \
  --now-epoch 1788600100
```

Every mutation requires the returned `--plan-hash` plus explicit `--apply`.
Output contains digests, counts and evidence references but no content or local
paths.

For an S3-compatible active store, place configuration and credentials in two
separate owner-only files and pass the configuration as the root:

```json
{"schema":"dev.kujolang.email.s3-store-config.v1","endpoint":"https://s3.example.net","region":"us-east-1","bucket":"kujo-email","prefix":"production","credential_file":"/secure/kujo-email-s3-credentials.json","cache_directory":"/var/lib/kujo-email/s3-cache","destination_policy":"deny_private","timeout_ms":30000,"fixture_http":false}
```

```bash
chmod 0600 /secure/kujo-email-s3.json /secure/kujo-email-s3-credentials.json
./bin/kujo-email blob-store status --root s3-config:/secure/kujo-email-s3.json
./bin/kujo-email cluster blob collect --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem \
  --root s3-config:/secure/kujo-email-s3.json --now-epoch 1788600000
```

Production mode requires HTTPS, private-destination denial, DNS pinning,
redirect refusal, a bounded timeout and an exact remote readiness probe. HTTP
and private destinations are available only behind two explicit test gates.
The local cache is exact-hash verified and mode 0700/0600. S3 inventory is
paginated and bounded at 10,000 objects per known tenant per collection run;
larger inventories fail closed and require smaller operational partitions.
Place both owner-only JSON files in service-owned directories that are not
writable by peer service accounts. The adapter rejects symlinked or non-0600
files, but current Kujo path reads do not provide an open-and-verify descriptor
primitive, so protecting the parent directories is part of the deployment
boundary. Inventory deliberately starts from tenant identifiers held in the
authoritative database; it collects pre-admission orphans for known tenants but
cannot reverse an unknown tenant hash. Require tenant creation before object
admission and monitor the bucket prefix for unexpected top-level hashes.
Use a separate filesystem CAS as the current backup root; this supports tested
S3-to-filesystem backup and filesystem-to-S3 restore. Live service validation,
provider-side encryption/versioning policy and production-scale multi-node
capacity remain production gates; a bounded 32-message/two-node scheduler
campaign is retained as development correctness evidence.

## PostgreSQL coordination profile

Put the PostgreSQL URL and public CA bundle in separate regular, non-symlink
owner-only files; never pass the URL as an argument or store either file's
contents in configuration output. The connector requires an explicit TCP host,
forces TLS 1.2+, peer trust and hostname verification, and ignores attempts to
weaken TLS through the URL.

```bash
chmod 0600 /secure/kujo-email-postgres.url
chmod 0600 /secure/kujo-email-postgres-ca.pem
./bin/kujo-email cluster init \
  --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem --now-epoch 1788566400
./bin/kujo-email cluster init \
  --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem --now-epoch 1788566400 \
  --plan-hash <returned-plan-hash> --apply
./bin/kujo-email cluster control publish \
  --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem \
  --version 1 --now-epoch 1788566401
./bin/kujo-email cluster control publish \
  --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem \
  --version 1 --now-epoch 1788566401 \
  --plan-hash <returned-plan-hash> --apply
./bin/kujo-email cluster node register \
  --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem \
  --node outbound-a --config-version 1 \
  --config-digest <64-hex-config-digest> --now-epoch 1788566402
./bin/kujo-email cluster status \
  --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem
```

The first `cluster init` and `cluster control publish` calls above return a
deterministic plan without mutation. Re-run the identical command with its
returned `--plan-hash <hash> --apply`. Node drain and activation use the same
contract. A changed argument or epoch changes the hash; a mismatched apply
returns `EMAIL_CLUSTER_PLAN_HASH_MISMATCH` and performs no mutation.

### PostgreSQL database disaster recovery

Drain every cluster service and node before backup. Create a mode-0700 backup
root, a mode-0600 encryption-key JSON file and a mode-0600 libpq service file.
The service file keeps credentials out of command arguments. Production service
sections must set `sslmode=verify-full` and an explicit `sslrootcert`. Paths for
`pg_dump`, `pg_restore` and `psql` must name absolute, executable regular files
with no group/other write bit rather than symlinks.

```json
{"schema":"dev.kujolang.email.cluster-backup-key.v1","key_id":"backup-2026-q3","key_material":"<secret-from-key-store>"}
```

```ini
[kujo_email_dr]
host=postgres.example.internal
port=5432
dbname=kujo_email
user=kujo_email_backup
password=<secret-from-key-store>
sslmode=verify-full
sslrootcert=/secure/postgres-ca.pem
```

```bash
./bin/kujo-email cluster database backup \
  --database-url-file /secure/kujo-email-postgres.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem \
  --pg-service-file /secure/kujo-email.pg_service.conf \
  --pg-service-name kujo_email_dr \
  --psql-bin /usr/lib/postgresql/16/bin/psql \
  --pg-dump-bin /usr/lib/postgresql/16/bin/pg_dump \
  --backup-root /backup/kujo-email \
  --encryption-key-file /secure/kujo-email-backup-key.json \
  --now-epoch 1788600000

# Repeat the identical command with the returned hash and --apply.

./bin/kujo-email cluster database restore \
  --database-url-file /secure/kujo-email-restore.url \
  --database-ca-file /secure/kujo-email-postgres-ca.pem \
  --pg-service-file /secure/kujo-email-restore.pg_service.conf \
  --pg-service-name kujo_email_dr \
  --psql-bin /usr/lib/postgresql/16/bin/psql \
  --pg-restore-bin /usr/lib/postgresql/16/bin/pg_restore \
  --backup-root /backup/kujo-email \
  --backup-id em_cluster_database_backup_... \
  --encryption-key-file /secure/kujo-email-backup-key.json \
  --now-epoch 1788600100
```

Backup binds the service to Kujo's active database identity, exports a
transaction snapshot, locks the exact 40-table schema-v9 inventory and refuses
non-quiescent state. Restore authenticates the encrypted archive, validates its
table of contents and runs one PostgreSQL transaction into an empty database.
If a process dies after commit but before its completion receipt, the next run
returns `EMAIL_CLUSTER_DATABASE_RESTORE_RECONCILE_REQUIRED`; inspect and apply
the exact plan from `cluster database restore-reconcile`. Replicate the archive,
manifest and receipts off-host, keep keys separately, and schedule disposable
restore drills. Key loss is irrecoverable, so retain every key referenced by a
retained manifest.

Schema v9 includes quarantine-release receipts and exact snapshot coverage.
Drain and stop all PostgreSQL nodes before upgrading; mixed old/new binaries
are unsupported. Restore older schema-v8 archives with the matching older
binary, then migrate before restarting nodes. See
[the quarantine-release upgrade contract](QUARANTINE_RELEASE.md#bounds-and-compatibility).

Publish control versions monotonically. The snapshot contains canonical
domains, scoped bcrypt credential hashes, send-limit policies, DKIM public
identities, relay credential fingerprints and IP-pool definitions; command
output contains only its digest and bounded counts. A retired version cannot
become active again, and a node cannot heartbeat or claim work under a
mismatched digest. Drain a node before replacement with `cluster node drain`; draining
nodes cannot acquire new leases. Workers must record `queue execution-start`
before network I/O and apply a result only while their lease is current. On
recovery, expired work that never crossed that boundary defers, while work that
did cross it quarantines to prevent a blind duplicate.

The integration gate creates an isolated database and proves two concurrent
migrators, eight competing Kujo worker processes, unique `SKIP LOCKED` claims,
rolling configuration compatibility, drain behavior, event atomicity and both
recovery paths. It also starts two independent HTTP nodes and proves one
payload-bound acceptance under a cross-node idempotency race, exact shared
quota charging, shared suppression and audited removal, body-free trace/queue
projections, scheduled delivery preservation and schema-valid shared-CAS
manifests:

```bash
make cluster KUJO=../kujo/target/debug/kujo
```

The test target also exercises an isolated TLS-enabled PostgreSQL process in
both Kujo runtimes and proves rejection of hostname mismatch, an untrusted CA,
plaintext fallback and unsafe CA-file modes. Plaintext exists only for the
local integration fixture when both `KUJO_EMAIL_ENV=test` and
`KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1` are set; never set either
gate on a deployed service.

For all cluster API, SMTP and scheduler nodes, set `KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE`,
`KUJO_EMAIL_CLUSTER_TLS_CA_FILE`, `KUJO_EMAIL_CLUSTER_CONFIG_VERSION`,
`KUJO_EMAIL_CLUSTER_CONFIG_DIGEST`, `KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1` and
`KUJO_EMAIL_SHARED_BLOB_DIR`. Production cluster mode requires this authority
even if the explicit flag is omitted. Every node must use the exact same audited
SQLite projection corresponding to the active immutable PostgreSQL snapshot.
PostgreSQL is then canonical for HTTP/SMTP acceptance,
idempotency, quotas, suppressions, queue leases, execution/attempt results,
events and trace projections; the shared CAS is canonical for message content.
The bounded gates exercise two submission nodes and two outbound scheduler
nodes. Domain, credential, send-policy, DKIM identity, relay and IP-pool drift
fails before production work; node-local DKIM private keys are also verified
cryptographically against the canonical public identity before signing.
Dynamic reputation and warmup state are authoritative in PostgreSQL schema v6;
`reputation`, `reputation evaluate`, `reputation evaluate-observed`, `warmup
status` and `warmup evaluate` use the cluster database whenever cluster mode is
enabled. Scheduler nodes must obtain an atomic shared guard reservation before
network execution. Service control, worker health and per-peer connection/rate
admission are authoritative in PostgreSQL schema v7. Use `cluster service status
<service-id>` for the versioned projection. `cluster service control <service-id>
<action>` returns a deterministic plan and mutation requires `--apply
--plan-hash <hash>`. Registration preserves an existing `PAUSED` or `DRAINING`
state, and scheduler, webhook, SMTP and HTTPS paths fail closed if active node or
exact configuration authority is lost. Node-local service rows have no authority
in cluster mode. PostgreSQL schema v8 is authoritative for DSN/ARF complaints,
unsubscribe, DMARC/TLS reports, provider evidence, suppressions and
feedback-derived Reputation Guard signals. `feedback list --tenant <id>` emits
the body-free machine projection while bounded raw reports remain in shared CAS.
Node-local streaming-upload
references fail closed until their metadata is shared, global blob retention is
incomplete, and the combined path has not passed a sustained production load
campaign.

## Inbound SPF pre-accept policy

`server smtp-inbound-service` always enables live SPF evaluation. The identity is the canonical `MAIL FROM` domain, or the accepted EHLO/HELO domain for `MAIL FROM:<>`; the client address always comes from `tcp_info` on the accepted socket. SPF `fail` and malformed-policy `permerror` reset the transaction with a permanent response, DNS `temperror` resets it with a temporary response, and pass/softfail/neutral/none continue to RCPT. Accepted messages persist the bounded evaluation and an immutable `email.authentication_observed` event before MIME parsing.

Local deterministic fixtures may supply replay DNS only through both controls:

```bash
KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1 KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 \
  ./bin/kujo-email server smtp-inbound --host 127.0.0.1 --port 2525 \
  --certificate-path test-cert.pem --private-key-path test-key.pem \
  --spf-fixture-file tests/fixtures/inbound-spf.json
```

The fixture must be a regular non-symlink JSON file no larger than 1 MiB. Omit the option to keep the fixture listener offline and mark its authentication observation as not evaluated. Do not use fixture observations as production evidence.

## Inbound DKIM verification

`server smtp-inbound-service` also enables live DKIM verification. After DATA is safely published and MIME headers pass their bounds, the verifier hashes the raw body without loading it into active Kujo memory, resolves `<selector>._domainkey.<signing-domain>` and records a normalized `email.dkim_observed` event before the final SMTP reply. It accepts at most eight signatures, uses only RSA-SHA256 relaxed/relaxed, requires From coverage, denies `l=`, and enforces RSA keys from 1024 through 4096 bits. Each valid signature is passed independently to DMARC alignment; DKIM alone does not decide final acceptance.

Deterministic DKIM fixtures require the same two environment gates and a separate exact file argument:

```bash
KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1 KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 \
  ./bin/kujo-email server smtp-inbound --host 127.0.0.1 --port 2525 \
  --certificate-path test-cert.pem --private-key-path test-key.pem \
  --spf-fixture-file tests/fixtures/inbound-spf.json \
  --dkim-fixture-file /secure/path/inbound-dkim-fixture.json
```

The DKIM fixture is also limited to a regular non-symlink JSON file of at most 1 MiB. Normal output stores domain, selector, result codes, key strength/fingerprint and evidence references; it never returns `b=`, DNS `p=` or PEM key material.

## Inbound RFC 9989 DMARC enforcement

After SPF, bounded MIME-header parsing and DKIM verification, inbound service mode evaluates RFC 9989 DMARC before sending its final SMTP reply. It requires exactly one safe RFC5322.From domain and discovers policy with a bounded DNS Tree Walk rather than a Public Suffix List. The engine distinguishes NXDOMAIN from NODATA, applies `np`, `sp`, `psd` and `t`, and aligns the authenticated SPF identity plus every valid DKIM signature. An aligned pass or policy `none` accepts; `quarantine` retains the private spool as `QUARANTINED`; `reject` returns `550 5.7.1 SMTP_DMARC_POLICY_REJECT`; temporary DNS failure returns `451 4.7.1 SMTP_DMARC_TEMPERROR`. Reject and temporary-error paths delete the raw spool after persisting body-free evidence.

Deterministic replay requires both fixture gates and an exact bounded DMARC file:

```bash
KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1 KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 \
  ./bin/kujo-email server smtp-inbound --host 127.0.0.1 --port 2525 \
  --certificate-path test-cert.pem --private-key-path test-key.pem \
  --spf-fixture-file tests/fixtures/inbound-spf.json \
  --dkim-fixture-file /secure/path/inbound-dkim-fixture.json \
  --dmarc-fixture-file /secure/path/inbound-dmarc-fixture.json
```

The DMARC fixture must be a regular non-symlink JSON file no larger than 1 MiB. Production inbound service mode always uses bounded live DNS. Ordinary status, event and trace output excludes policy TXT values, signatures and message bodies.
