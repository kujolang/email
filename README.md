# Kujo Email

[![Version](https://img.shields.io/badge/version-0.1.0-black)](https://github.com/kujolang/email)
[![License](https://img.shields.io/badge/license-MIT-lightgrey)](LICENSE)
[![built with Kujo](https://img.shields.io/badge/built%20with-Kujo-white.svg)](https://github.com/kujolang/kujo)

The [2026-09-06 hardening record](evidence/precert-hardening/README.md) tracks
input, HTTPS admission and SDK fixes, local measurements and remaining gaps.
Agents can add `--compact` to CLI commands for identical JSON without pretty
whitespace. The [runtime follow-up](evidence/runtime-followup/README.md) resolves
the imported callback defect and adds DNS, delivery-stage and UTF-8 storage
regressions. Public production certification is still incomplete.

The local preview targets the published **Kujo 1.11.0** runtime. Install that
version using the [Kujo installation guide](https://github.com/kujolang/kujo/blob/v1.11.0/INSTALLATION.md).
See [verification](docs/VERIFICATION.md) for maintainer checks and runtime
provenance.

Kujo-native, deterministic, agent-first email infrastructure. This repository implements SMTP and HTTPS submission, durable queues, gated direct and relay delivery, and scoped machine contracts. Local mode does not send Internet mail. Live delivery requires explicit authorization and configuration; [production certification remains incomplete](docs/PRODUCTION_READINESS.md).

## Local preview

Start in the Email checkout or the installed Kennel package directory so Kujo
can discover the bundled Doctor profile. The steps below use local state and
the reserved example domain.

```bash
export KUJO_EMAIL_STATE_DIR="$PWD/.email"
./bin/kujo-email init example.com
./bin/kujo-email migration status
./bin/kujo-email-mcp --self-check
kujo doctor email --json
```

Doctor returns exit code 1 for this local setup because the public mail checks
are unmet. Download the [0.1.0 source preview](https://github.com/kujolang/email/releases/tag/v0.1.0) from GitHub. Maintainers can build and install
a local test artifact using the [clean-install check](docs/VERIFICATION.md).

## Quickstart

```bash
make check
make test
make sdk-packages
export KUJO_EMAIL_STATE_DIR=.email
export KUJO_EMAIL_NOW=2026-08-31T00:00:00Z
./bin/kujo-email init example.com
./bin/kujo-email migration status
./bin/kujo-email key rotate --domain example.com --selector k1
./bin/kujo-email dns plan --domain example.com --provider manual
# Cloudflare reads a reviewed 0600 credential file; no token is accepted on the CLI.
./bin/kujo-email dns plan --domain example.com --provider cloudflare --credential-file .email/cloudflare.json
# Apply requires the exact returned hash and remains separately live-gated.
KUJO_EMAIL_ENABLE_DNS_APPLY=1 ./bin/kujo-email dns apply --domain example.com --provider cloudflare --credential-file .email/cloudflare.json --plan-hash em_dns_plan_... --apply
./bin/kujo-email dns verify --domain example.com --selector k1
./bin/kujo-email host check --domain example.com --port 465
kujo doctor email --deep --json
./bin/kujo-email route plan --destination customer.example --mode direct
# Relay credentials are read only from an owner-only JSON file, never CLI arguments.
./bin/kujo-email relay add --name primary --host relay.example.net --port 587 --credential-file .email/relay-primary.json --apply
./bin/kujo-email route plan --destination customer.example --mode relay --relay-config primary
# Sending remains opt-in and requires a currently owned queue lease.
KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 ./bin/kujo-email queue deliver-relay --message-id em_msg_... --worker worker-1 --now-epoch 1788180000 --relay primary --apply
./bin/kujo-email send --from billing@example.com --to customer@example.net --kind transactional --subject Receipt --text 'Thanks for your order' --idempotency-key order-123
./bin/kujo-email credential create --name local-api --scopes email:send:transactional,email:message:read-own,email:blob:write --secret-output-file .email/local-api.secret --apply
# A separate owner-only credential constrains the local MCP adapter.
./bin/kujo-email credential create --name local-mcp --scopes email:send:transactional,email:message:read-own,email:suppression:check --secret-output-file .email/local-mcp.secret --apply
./bin/kujo-email-mcp --api-base-url http://127.0.0.1:8082 --port 8942 --credential-file .email/local-mcp.secret
./bin/kujo-email unsubscribe configure --base-url https://mail.example.com --apply
./bin/kujo-email unsubscribe key-rotate --secret-output-file .email/unsubscribe-next.secret --apply
./bin/kujo-email unsubscribe key-activate --key-id em_sign_... --now-epoch 1788180000 --apply
./bin/kujo-email webhook add --name inbound-app --url https://app.example.net/email/inbound --events email.inbound_parsed --secret-output-file .email/inbound-app.secret --apply
./bin/kujo-email server start --host 127.0.0.1 --port 8082
# Retention mutation always requires a reviewed, exact plan hash.
./bin/kujo-email artifact collect --now-epoch 1788220800
```

CLI machine output uses `dev.kujolang.email.cli.v1`; HTTP responses use `dev.kujolang.email.api.v1`. Marketing and subscription mail require consent; Kujo Email automatically creates signed RFC 8058 one-click headers from a tenant-bound managed signing key. Secrets are generated into new mode-0600 files, referenced by fingerprint and never returned in JSON. Every accepted bulk recipient stores the exact key identifier so queued wire materialization remains stable across rotation; retirement is blocked while a live queue entry still references the grace key. Plaintext environment secrets are accepted only by the explicit offline fixture gate. Suppression is checked before queue insertion. Credentials are tenant-bound, bcrypt-hashed, scope-limited and written once to a mode-0600 file; secret values never appear in JSON. `server start` remains a loopback development surface. The separately gated `server https-service` profile provides native TLS and arbitrary binding for production deployment work, but still reports `production_ready: false` until the remaining release gates pass.

SQLite startup validates an exact contiguous 39-version migration history. An
upgrade takes a `BEGIN IMMEDIATE` lock, applies compatibility work and its
version stamp atomically, and fails closed on gaps, renamed migrations or a
newer schema. `migration status` emits the stable
`dev.kujolang.email.migration-status.v1` contract. An interruption fixture
proves rollback preserves queued messages, suppressions and reputation state;
this is single-node SQLite evidence for the complete service path.

An additional `cluster` command family provides a tested PostgreSQL
coordination profile. It uses a mode-0600 database-URL file, transactionally
locked migration, monotonic configuration versions, heartbeat/drain state,
multi-process `SKIP LOCKED` claims, immutable transition events and
ambiguity-safe lease recovery. Remote connections also require an exact
mode-0600 CA bundle and the Kujo `db_connect_postgres_tls` primitive, which
forces TLS 1.2+, peer trust and hostname verification even if the URL requests
plaintext. Plaintext is available only behind both `KUJO_EMAIL_ENV=test` and
`KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1` for loopback fixtures.
Queue rows contain tenant-bound opaque payload references. When the cluster URL,
configuration version and initialized shared-filesystem CAS are configured,
HTTP submission writes canonical submission/recipient metadata, shared quota
reservations, suppressions, immutable acceptance events and queue rows in one
PostgreSQL transaction. Multiple API nodes converge on the same payload-bound
idempotency identity; trace, queue status, suppression check and audited removal
read that shared state. Bodies, HTML, attachments and a versioned delivery
manifest remain tenant-partitioned behind `blob:sha256:` references rather than
entering PostgreSQL. Authenticated SMTP submission also adopts the shared
PostgreSQL/CAS acceptance transaction in cluster mode. Immutable PostgreSQL
control snapshots authorize domains, scoped bcrypt credentials, send-limit
policies, DKIM public identities, relay credential fingerprints and IP-pool
definitions. Production cluster API, SMTP and scheduler paths rebuild and
verify the exact local snapshot before work; drift, retired snapshots and
missing authority fail closed. Outbound workers also prove the node-local
mode-0600 DKIM private key against the canonical public identity before signing.
Scheduler nodes use PostgreSQL leases/results and verified shared-CAS
materialization. PostgreSQL schema v5 atomically records every manifest/body/
attachment reference and provides bounded exact-plan collection plus verified
content backup/restore. Schema v6 makes Reputation Guard snapshots, warmup
ceilings, provider observations, signals and pre-network capacity reservations
authoritative across scheduler nodes. Schema v7 makes scheduler, SMTP, HTTPS and
webhook control generations, worker health and per-peer admission leases
PostgreSQL-authoritative across nodes. Schema v8 makes DSN, ARF, unsubscribe,
DMARC, TLS-RPT and provider feedback mutation atomic across nodes, retains raw
evidence in shared CAS, and updates shared suppression/Reputation Guard state.
The same content contract can use the Kujo-native S3-compatible adapter with
streaming SigV4 transfer, bounded pagination, strict HTTPS/SSRF controls,
tenant-hashed keys and PostgreSQL-coordinated backup/restore and collection.
Live external-S3 certification and production-scale multi-node capacity remain
incomplete; a bounded 32-message/two-node scheduler campaign passes.
The cluster metadata plane also provides identity-bound, plan/apply PostgreSQL
logical backup and empty-target restore with streaming authenticated encryption,
exact schema/count verification and explicit post-commit crash reconciliation.
See `docs/OPERATIONS.md` and run `make cluster s3-object-store`.

Every tenant, sending domain and API/SMTP credential receives a versioned
conservative 5-minute and hourly recipient ceiling. Submission atomically
checks and reserves tenant, credential, sender-domain and per-destination
buckets before queue insertion. Exact idempotent replay is not charged again;
denial returns `EMAIL_SEND_LIMIT_EXCEEDED`, a bounded retry interval and a
body-free evidence reference. Operators use `limit list|set|remove|decisions`;
mutations require a deterministic plan hash, explicit `--apply` and an audit
reason.

DNS is canonical desired state, not opaque provider mutation. `dns plan`
normalizes current records, deterministically classifies every change as
`create`, `update`, `delete`, `unchanged`, `blocked`, or `manual`, and treats
PTR as an infrastructure-provider action. Exact plan hashes, explicit apply,
an additional deletion approval, ownership markers and immutable content-free
receipts protect the Cloudflare adapter. Unmanaged conflicts and proxied mail
hosts fail closed. See `docs/DNS.md`; Route 53 remains incomplete.

The only diagnostics command is the canonical `kujo doctor email`. Its stable JSON contract is `schemas/doctor-profile.schema.json`; the profile is read-only, forwards `--deep`, emits explicit readiness and production-send fields, and can be discovered outside this repository by setting `KUJO_PACK_PATH` to the distributed `.kujo/packs/email` directory. Deep mode never mutates DNS, keys, queues, or sends mail.

The fixture-gated `server smtp-submission` profile remains available for serial protocol fixtures. Explicitly enabled `server smtp-inbound-service` and `server smtp-submission-service` profiles use bounded concurrent Kujo workers, one SQLite/WAL connection per worker, socket-derived peer-IP admission, global concurrency ceilings, per-IP active/rate limits and expiring crash-safe connection leases. SMTP DATA is received as raw octets into a retained, bounded, mode-0600 Kujo private-spool handle, atomically published with an incremental SHA-256 receipt and never accumulated as a whole during network intake. Post-receive MIME processing strictly streams identity, Base64 and quoted-printable leaf ranges, caps decoded output and lines, validates ASCII/UTF-8 charset claims, hashes decoded content and retains only a 32-byte in-process inspection prefix. The optional Kujo-native `clamd` INSTREAM adapter sends only bounded raw message bytes to an unauthenticated loopback socket. Clean results release only scanner-only quarantines; malware, scanner failures, executables, content mismatches and other unsafe policy reasons remain quarantined with stable reason codes. Malformed encodings are rejected with body-free evidence. Real ClamAV 1.5.4 interoperability with officially verified, less-than-48-hour-old signatures is retained as a content-free clean/EICAR receipt. `server spool-recover` provides read-only deterministic plans and explicit `--apply` quarantine receipts for old unreferenced temporary or published spools. Submission supports authenticated STARTTLS and RFC 8314 implicit TLS (`--implicit-tls`, port 465 by default); implicit TLS completes before any greeting and is rejected for inbound profiles. Both transports reuse scoped revocable AUTH PLAIN/LOGIN credentials, bind the envelope sender to the tenant and apply suppression before queue insertion. TLS certificate/key files are reloaded and validated for every newly accepted connection; invalid handshakes or mismatched rotations fail closed without a plaintext greeting. Durable plan/apply `server control drain|resume` state lets workers stop accepting new connections, finish active sessions and exit with a machine-readable drain receipt. The HTTPS service uses bounded Kujo workers, one SQLite/WAL connection per worker, strict HTTP/1.1 framing, TLS 1.2+, socket-derived admission, request/session timeouts and per-connection certificate reload. Its `PUT /v1/blobs` route checks authorization and metadata before body intake, streams 1..20 MiB attachments into private storage, publishes without replacement and returns an opaque single-submission upload reference. Outbound delivery streams private multipart/DKIM artifacts through file ranges. All Internet-facing services still report `production_ready: false`: Linux supervision, multi-node soak and live public evidence remain incomplete.

Open-relay readiness is fail closed. An operator pins a revocable external probe
key, issues a one-hour `host relay-challenge`, runs
`tools/open_relay_probe.kujo` from a separately administered public host, and
applies the exact signed receipt with `host relay-verify`. The probe exercises
nine unauthenticated relay bypass cases without sending `DATA`; Doctor and live
delivery require the immutable receipt to exist and remain within its 24-hour
maximum lifetime. See `docs/OPERATIONS.md` for the plan/apply workflow.

Terminal outbound blobs, generated MIME bodies and immutable SMTP wire files
have a bounded deterministic collection workflow. `artifact collect` is
read-only by default; apply requires its exact plan hash, revalidates every
private file, preserves hashes/events/traces, emits no content or local paths,
and durably reconciles interruption after unlink. It also collects expired
available uploads and aged process-killed HTTP upload spools. Active queue
artifacts are never eligible.

Tenant events can be routed through durable signed webhooks. Creation uses plan/apply and a mode-0600 managed signing key; deliveries carry a canonical body-free event, timestamp, idempotency key, key identifier and HMAC signature. Rotation creates a private `NEXT` key, validates storage before activation, dual-signs during a bounded grace window, and requires an audited retirement after grace. Key listings expose fingerprints and state, never paths, secrets or audit text. Worker leases, deterministic retries and dead-letter state are persistent. Production destinations require HTTPS, pinned public DNS answers, no redirects and a 64 KiB response ceiling. The explicitly enabled `server webhook-service` profile dispatches bounded batches through at most 32 capability-restricted Kujo children, persists body-free health, supports plan/apply pause/resume/drain, and retries an expired killed-child lease with the same delivery identity. It remains `production_ready: false` pending sustained load and live public-destination evidence.

Outbound queue execution has an explicitly enabled supervised single-node profile: `server scheduler-service`. It starts at most 32 capability-restricted Kujo child workers, applies destination/message-kind Reputation Guard policy before each lease, executes direct, relay, or controlled direct-then-relay routes, persists body-free heartbeats and restart evidence, and supports plan/apply pause, resume, drain, and status control. Worker timeouts and restart budgets are bounded; interrupted network execution is recovered to quarantine. Recognized long-lived server commands explicitly select Kujo's externally supervised no-deadline scheduler mode; ordinary commands retain the finite default. All five units pass local Ubuntu systemd activation, 130-second soak, forced-restart and VM-reboot recovery evidence. The service remains `production_ready: false` pending public-host, DNS/provider and live-delivery evidence; the measured local HTTPS path is not production-capacity ready.

`artifact collect` applies one content-free exact-hash retention contract to terminal outbound artifacts, interrupted uploads, inbound SMTP raw messages, normalized DSN/ARF and DMARC/TLS reports, and provider observations. It is read-only until the caller supplies the exact plan hash with `--apply`; active queue content and fresh provider evidence remain retained, while normalized facts and immutable receipts survive raw-content deletion.

Inbound feedback can be consumed directly from a tenant-owned retained SMTP
message with `feedback ingest-inbound <inbound-id> --type
dsn|arf|dmarc-failure`. The command requires exact RFC 3464/RFC 5965
`multipart/report` structure, a private mode-0600 source whose size and digest
still match the inbound receipt, a null DSN return path, and aligned passing
DMARC, DKIM or SPF from the persisted SMTP authentication observation. It then
reuses the canonical idempotent feedback transaction; ordinary output contains
only normalized facts and evidence references. Provider-specific origin
policies add exact Yahoo CFL and operator-pinned Microsoft JMRP identities
before this transaction; live enrollment evidence remains incomplete.

Google Postmaster Tools and Microsoft SNDS observations are explicit
destination-scoped Reputation Guard inputs. Google uses its official v2 API;
SNDS accepts a bounded operator-normalized export and isolates the enrolled
portal access URL behind an exact-host mode-0600 boundary while refusing an
undocumented live response format. Yahoo CFL requires Yahoo's published exact
envelope sender and passing `arf.mail.yahoo.com` DKIM. Microsoft JMRP requires
operator-pinned identities because Microsoft does not publish stable reporter
origins. Both complaint adapters require the configured report recipient and
sending domain before canonical suppression/reputation mutation. Provider data
never clears a stricter local quarantine. Live enrollment evidence remains
outstanding.

Live DNS, TLS, bounded HTTP/compression handling, socket metadata/timeouts/source binding, strict base64-to-UTF-8 credential decoding and SSRF-safe callback delivery require Kujo core commits `5d9fdc2`, `32df023`, `7e3cd9d`, `bd1fdd0`, `d7c7db2`, `64b3342`, `768e09d`, `d8882b2`, `ea4f173` and `293c65f`, or a later release containing them. The last commit exposes bounded DNS negative-response identity so RFC 9989 can distinguish NXDOMAIN from NODATA without parsing prose. DKIM rotation creates a 2048-bit RSA key in a mode-0600 private file and returns only its public DNS plan/fingerprint; verification must pass before activation, prior active selectors enter a grace state, and retirement requires an audit reason. DNS verification is read-only. Host checking performs a verified implicit-TLS handshake and records only public negotiation metadata and certificate fingerprints.

Concurrent inbound SPF also requires Kujo core commit `2a5612c`, which gives CLI and interpreter async workers a fixed bounded stack budget and prevents the prior deterministic worker-stack overflow under two simultaneous SPF sessions.

Inbound DKIM requires Kujo core commit `aa73492`, which adds filesystem-read-gated streaming relaxed/simple CRLF range hashing and normalized RSA PEM/DER inspection. These are reusable runtime primitives; DKIM parsing, DNS policy and verification remain Kujo Email source.

Canonical Doctor integration requires Kujo core commit `12b07f2`, which forwards profile arguments and preserves bounded readiness data through Doctor composition. The same commit adds immutable, database-capability-gated read-only SQLite inspection so diagnostics cannot create, migrate, or write Email state.

See [runnable offline examples](examples/README.md), [production readiness](docs/PRODUCTION_READINESS.md), [architecture](docs/ARCHITECTURE.md), [security](docs/SECURITY.md), [service supervision](docs/SERVICE_SUPERVISION.md), [HTTP API reference](docs/API.md), [SDK reference](docs/SDK.md), [MCP reference](docs/MCP.md), and [traceability](docs/TRACEABILITY.md).

Inbound SMTP service mode performs SPF before accepting recipients or DATA. It evaluates the envelope sender domain against the IP obtained from the accepted socket, uses the EHLO/HELO identity for a null reverse path, expands RFC 7208 macros from the real sender/HELO/receiver/time context, bounds forward-confirmed `%{p}` and PTR processing, and source-labels bounded publisher explanations. It rejects `fail` and `permerror`, defers `temperror`, and retains pass/softfail/neutral/none observations for later DKIM/DMARC processing. Offline SMTP fixtures remain network-free unless an exact bounded DNS fixture is explicitly enabled with `KUJO_EMAIL_ALLOW_DNS_FIXTURE=1` and `--spf-fixture-file`; production service mode defaults to live bounded DNS and has no caller-supplied client-IP override.

After bounded DATA spooling and MIME transfer inspection, inbound mode verifies up to eight RSA-SHA256 relaxed/relaxed DKIM signatures before returning the final SMTP reply. It hashes the raw body through a bounded streaming Kujo primitive, performs bounded live selector TXT lookup, requires From coverage, denies `l=`, enforces 1024–4096-bit RSA keys and persists only normalized results and fingerprints. It then enforces RFC 9989 DMARC with bounded DNS Tree Walk discovery, strict/relaxed SPF and per-signature DKIM alignment, `np`/`sp`/`psd`/`t` semantics and exact NXDOMAIN/NODATA handling. Reject and temporary-error outcomes retain only body-free observations and delete the raw spool; policy or content quarantine retains private evidence and emits an explicit event. Offline DKIM and DMARC replay additionally requires `KUJO_EMAIL_ALLOW_DNS_FIXTURE=1` plus the corresponding bounded fixture file. Service output continues to report `production_ready: false` because Linux supervision, multi-node soak and live public evidence remain incomplete. Current-signature local ClamAV interoperability does not substitute for deployment-host supervision.
