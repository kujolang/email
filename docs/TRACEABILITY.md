# Requirement traceability

## 2026-09-04 RFC 2047/RFC 2231 charset and parameter evidence update

R22–R26 and R39–R44 now include strict bounded legacy charset conversion for
encoded words and MIME parameters. The minimal capability probe in
`evidence/capability-gaps/charset-decode-gap.kujo` first proved that Kujo had no
generic charset decoder; Kujo core commit `9c59c84` adds the reusable
capability-free `decode_charset` primitive with explicit 64 MiB input/output
ceilings, no replacement, exact MIME ISO-8859-1 behavior and VM/interpreter
parity. Email now decodes RFC 2047 B/Q words with optional language metadata
and RFC 2231 single/continued parameters with exact percent decoding,
out-of-order reconstruction, duplicate/gap/ambiguity denial and post-decode
filename safety. Kujo core commit `52aac34` additionally supplies the reusable
filesystem-read-gated streaming transfer-plus-charset converter. Email applies
it to text leaves with no persisted prefix, separate raw/normalized hashes and
strict malformed/NUL/expansion failures. Evidence is 47 IMF and 53 MIME
assertions in each Kujo mode, 14 IMF and 25 MIME Python/schema interoperability
checks, 52 focused transfer/charset checks and 20 independent inbound checks.

The current R17–R26 evidence additionally includes complete bounded To/CC/BCC,
Reply-To, text/HTML, custom-header, attachment, metadata, schedule and scoped
route/pool submission. A canonical request digest rejects mismatched idempotency
replays; one parent transaction creates per-recipient queue identities and
private content blobs. `tests/message_test.kujo`, `tests/mime_outbound.sh`,
`tests/api_integration.sh`, `tests/sdk_clients_test.sh` and
`tests/smtp_interop.sh` prove VM/interpreter normalization, bounded deterministic
multipart/Base64 output, BCC privacy, attachment fidelity, streamed DKIM
verification through OpenSSL, exact immutable retry artifacts and all SDK shapes.
Kujo commit `d62dd01` supplies the reusable fixed-memory private-spool range
transform. Earlier table wording that calls outbound streaming or complete
submission shapes deferred is superseded. The new `PUT /v1/blobs` route and
three SDKs now stream attachment intake. The separately gated native HTTPS
profile now runs the same canonical handlers through bounded workers, strict
HTTP/1.1 framing, TLS 1.2+, per-IP admission, certificate reload, durable
drain/resume and process-kill lease recovery. Live public deployment evidence
remains incomplete.

## 2026-09-04 authenticated feedback MIME evidence update

R27–R44 now include bounded full-MIME extraction and trusted inbound-origin
authentication for RFC 3464 DSNs, RFC 5965 complaints and RFC 9991 DMARC
failure reports. `feedback ingest-inbound` accepts only a tenant-owned retained
SMTP artifact whose mode, size and SHA-256 still match, validates exact
`multipart/report` type/part/encoding rules, requires a null DSN return path and
aligned passing persisted DMARC/DKIM/SPF, then reuses the canonical idempotent
feedback transaction. Evidence is 54 checks in both Kujo execution modes and
23 independent integration checks. Public reporter-specific trust adapters
and live provider evidence remain incomplete.

## 2026-09-04 deterministic DNS plan/apply evidence update

R22–R26 and R52–R61 now include canonical provider-neutral desired state and a
Cloudflare API adapter in `src/dns_provider.kujo`. Plans normalize provider
order, emit exact stable hashes, classify create/update/delete/unchanged/
blocked/manual, insert the real selected DKIM public key, keep PTR separate,
refuse unmanaged conflicts and unsafe mail-host proxying, and never delete
unknown records. Apply requires an exact reviewed hash, explicit mutation gate,
an additional deletion approval, and a mode-0600 exact-zone token file. Durable
receipts contain only request hashes and evidence identifiers. Evidence is 22
Kujo unit checks, 38 CLI/provider integration checks, two JSON Schemas and
migration 34; the overall ordered history now reaches migration 36. Live Cloudflare mutation/propagation and Route 53 remain
incomplete. This update supersedes the table's older `plan-only DNS` and
`33-version` descriptions.

The full requirement text is in `MEGA_PROMPT.md`. This matrix records honest implementation disposition.

The 2026-09-04 IMF update adds `src/imf.kujo` and
`schemas/imf.schema.json` as the canonical bounded address/date/identifier/
encoded-word boundary. It covers mixed RFC 6854 groups and mailboxes, required
root Date/From and conditional Sender, Message-ID lists, RFC 2047 B/Q words and
76-octet folding, explicit raw UTF-8-header denial under the non-SMTPUTF8
profile, case-preserving local parts across all SDKs, and migration 36.
Forty-seven Kujo IMF, 53 MIME, 35 SMTP and 17 independent IMF Python checks pass;
the separate MIME oracle passes 25 checks.
Complete obsolete RFC 5322 grammar remains explicitly partial.

The 2026-09-04 SMTPUTF8 boundary update closes the ambiguous ASCII-only state
for R22–R26 and R49. The extension is not advertised; valid UTF-8 reverse and
forward paths receive the RFC 6531 `550/553 5.6.7` responses, explicit
`SMTPUTF8` MAIL parameters are rejected, and canonical submission plus both
outbound serializers fail before persistence or network execution. Evidence is
41 state-machine assertions, 28 message-contract assertions, 35 serializer
assertions and 31 independent TCP interoperability checks. Full SMTPUTF8 and
RFC 6532 support remain optional and explicitly deferred.

The 2026-09-04 RFC 8314 update closes the local implicit-TLS submission gap in
R22-R26. Both serial and bounded service profiles complete TLS before the SMTP
greeting, default to port 465, expose a stable transport discriminator, require
the same scoped AUTH contract, reject the mode for inbound service, and contain
malformed handshakes. Evidence is 44 state-machine assertions and 27 independent
configuration, `SMTP_SSL`, TLS-version, capability, persistence, schema and
secrecy checks. Live public-listener evidence remains incomplete.

| Requirements | Disposition | Implementation | Verification/evidence |
|---|---|---|---|
| R01–R06 principles | partial | `src/core.kujo`, machine envelopes, local-only fail-closed defaults | `tests/core_test.kujo` |
| R07–R11 discovery/workflows/gaps | partial | PackWrite `agent/`, Loop config, gap report | PackWrite validation; `.loop-engineering/` |
| R12–R16 boundary/architecture/CLI/Doctor | partial | architecture, SQLite CLI, sole canonical `kujo doctor email` workflow-pack profile, explicit readiness and production-send fields, immutable read-only state inspection, forwarded deep intent, signed external relay challenge/receipt status and freshness | `tests/doctor_profile_integration.sh` proves 28 no-config/configured/schema/out-of-repo/human/read-only/no-competing-command checks; Kujo CLI/capability tests; signed-relay integration; remaining live Doctor checks are incomplete |
| R17–R21 typing/API/SDK/MCP/schemas | partial | message policy, authenticated loopback development API plus native bounded concurrent HTTPS submission/streaming-upload/trace/suppression/feedback and read-only control-plane API, canonical Kujo SDK, zero-runtime-dependency installable Python/TypeScript packages, deterministic package builder and digest receipt, runnable loopback MCP adapter for scoped send/trace/suppression/domain/reputation/queue/events/DNS-plan/Doctor using the same canonical API, public one-click route contract, webhook/delivery/provider-reporter schemas, OpenAPI and JSON schemas | 102 API, 49 feedback API, 22 webhook policy, 73 cross-language SDK, 25 byte-reproducible packaging/install/schema checks, 49 MCP runtime/security/pagination/tenant-isolation checks, 18 upload process-kill recovery, 36 concurrent HTTPS and independent HTTPS security checks including real Kujo VM calls; live public deployment deferred |
| R22–R26 SMTP/TLS/DNS/host/routes | partial | versioned inbound/submission state, bounded RFC 5322/RFC 2047 IMF and RFC 2231 parameter contracts, serial fixtures plus opt-in bounded concurrent STARTTLS inbound and scoped AUTH submission services, native bounded HTTPS with per-connection certificate reload, isolated SQLite/WAL worker connections, socket-derived per-IP active/rate admission with expiring leases, raw-octet-safe partial-read framing, receive-time line-framed DATA through a retained bounded private spool, file-range MIME parsing and hashing, atomic mode-0600 publication and deterministic stale-spool plan/apply quarantine, reply parser/signed serializer/source-bound client, verified-STARTTLS relay AUTH transport, tenant-bound plan/apply relay configuration with owner-only external credentials and opaque refs, signed external no-DATA relay probe plus freshness-bound Doctor/live-delivery receipt gate, durable opt-in direct/relay execution, normalized MX/implicit/null-MX routing, controlled authenticated relay fallback, ambiguous/interrupted execution quarantine, DNS desired/verify, deterministic MTA-STS policy service, TLS host readiness; Kujo core commits `5d9fdc2`, `32df023`, `bd1fdd0`, `d7c7db2`, `d8882b2`, `f0b7c6a`, `389b554`, `eaff4f3`, `6f5b487`, `fbc06b5`, `48f3c3a`, `30f39c9`, `9c59c84` | 31 state assertions, 9 relay negatives, 8 signed-receipt assertions, 44 relay readiness/probe integration checks, 35 SMTP assertions, 47 IMF assertions in both runtimes, 17 independent IMF checks, 53 MIME assertions in both runtimes, 25 MIME interoperability/schema checks, 73 outbound, 31 serial inbound, 35 serial submission, 27 concurrent SMTP, 36 concurrent HTTPS plus HTTPS security, 26 streaming-DATA, 13 streaming-MIME, 38 spool-recovery, 20 real partial-inbound process-kill, 7 relay configuration policy, 18 relay configuration integration, 21 route policy, 10 route integration, 15 pre-response plus 24 post-DATA direct/relay process-kill checks and 22 MTA-STS checks; live Internet evidence and the supervised production profile remain incomplete |
| R27–R31 queue/retry/Guard/warmup/feedback | partial | WAL queue/leases/attempts, deterministic retry, immutable destination/kind signal ledger, evidence-capped observed-window evaluation, explicit multi-signal Reputation Guard, scoped rate/concurrency/quarantine/warmup ceilings, conservative warmup, deterministic pools with verified source-bound SMTP sockets, persistent snapshots, normalized transactional DSN/ARF/TLS-RPT/DMARC aggregate ingestion, bounded Google Postmaster v2 and Microsoft SNDS inputs that can only tighten destination-scoped delivery, exact Yahoo CFL reporter authentication, operator-pinned Microsoft JMRP reporter authentication, and supervised single-node direct/relay scheduling with durable worker health and control | 17 core, 33 Guard/warmup/pool, 29 observed-signal integration, 15 destination-scheduler and 26 supervised-service checks, 31 provider normalization/guard, 40 provider integration and 29 reporter-origin/complaint tests, plus feedback/parser/API suites; live provider enrollment/interoperability, public interface readiness, sustained load and end-to-end multi-node service wiring remain deferred |
| R32–R38 complaint/suppression/unsubscribe/auth | partial | bounded full-MIME DSN/complaint ARF/RFC 9991 retained-inbound ingestion with trusted aligned origin authentication, exact Yahoo CFL and operator-pinned Microsoft JMRP origins, TLS-RPT, exact RFC 9990 aggregate normalization/persistence, suppression and one-click policy, tenant managed HMAC key lifecycle with immutable per-link key binding, recursive RFC 7208 SPF including macros/PTR/exp, RFC 9989 enforcement, RSA-SHA256 DKIM signing and bounded inbound verification, selector lifecycle and signed SMTP wire | 54 feedback checks in both runtimes, 23 retained-inbound integration checks, 29 provider reporter checks, 30 managed unsubscribe checks plus SMTP rotation interoperability, 30 RFC 9990 checks in each runtime, 17 aggregate persistence checks and 16 RFC 9991 persistence checks plus 46 SPF policy, 36 evaluator, 11 CLI and 22 real SMTP-context checks; live provider enrollment and SPF authorization remain incomplete |
| R39–R44 hostile inbound/MIME/webhook/bounce/pools | partial | bounded SMTP session/DATA policy, raw-octet-safe loopback listener with receive-time private spooling, body-free file-range MIME transfer and registered-charset inspection with crash-artifact quarantine, bounded MIME/IMF parser including strict RFC 2231 filenames, exact-hash inbound/provider raw-evidence retention, durable tenant event-to-webhook routing, managed active/grace HMAC keys and dual signatures, timestamp/idempotency contract, SSRF/DNS-rebinding/redirect controls, deterministic retry/dead-letter, a bounded supervised webhook dispatcher and IP pools | 31 state, 31 listener interoperability/security, 26 streaming-DATA, 13 streaming-MIME, 38 spool-recovery, 31 evidence-retention, 52 transfer/charset-inspection, 20 inbound-content-policy, 9 relay-negative, 53 MIME adversarial/semantic checks in both runtimes, 25 independent MIME/schema checks, 22 webhook policy, 24 managed-key, 14 webhook-supervisor unit and 29 concurrent/control/killed-child integration checks; live scanner deployment, sustained webhook load/public delivery and broader inbound crash proof remain incomplete |
| R45–R51 tenancy/auth/models/events/trace/config | partial | shared tenant-bound bcrypt credential contract across HTTP/SMTP, scopes, revocation/expiry, sender authorization, immutable events and tenant-scoped body-free trace | 45 CLI integration, 38 API, 32 SMTP submission and 26 cross-tenant adversarial API checks covering domains, health, trace, queue, events, reputation, DNS, Doctor, suppressions, sender identities and blobs; sustained multi-tenant load deferred |
| R52–R61 mutation/research/security/scale/lifecycle | partial | plan/apply DNS, send-limit policy, managed signing-key and provider-reporter lifecycles, DNS-pinned/no-redirect callback/provider transport, dated matrices, threat model, deterministic generated fuzz corpus for all mandated protocol parser classes, bounded AddressSanitizer coverage-guided binary fuzz targets for gzip/ZIP attachment expansion, bounded exact-hash plan/apply collection for terminal outbound blobs/MIME/wires, expired available uploads and interrupted HTTP spools with crash reconciliation and content-free receipts, tenant-partitioned shared-filesystem CAS, exact contiguous 39-version SQLite migration history with atomic locked upgrade/restart and stable status | docs/Eval, 2,050 deterministic parser assertions per runtime with an identical corpus digest, reviewed-seed native gzip/ZIP libFuzzer runs (4,124/4,297 executions) without crash/timeout/OOM artifact, 52 artifact lifecycle, 18 HTTP-upload interruption, 46 abuse-limit, 24 webhook-key, 30 unsubscribe-key, 32 ordered migration checks and shared CAS multi-process/MIME evidence, send-limit schemas, `schemas/artifact-collection.schema.json`, `schemas/blob-upload.schema.json`, `schemas/blob-store.schema.json`, `schemas/signing-key.schema.json`, `schemas/provider-reporter.schema.json`, `schemas/migration-status.schema.json` and Kujo commits `64b3342`/`768e09d`/`8910418`/`fb5c0e8`/`2a02a3d`; long fuzz soak/load, global CAS retention and end-to-end PostgreSQL service adoption deferred |
| R62–R66 secrets/docs/local/replay/examples | partial | local state exclusion, docs, deterministic clock and provider cassettes, ten machine-discoverable offline example scenarios that reuse independently asserted acceptance fixtures and forcibly disable live transport | quickstart, `examples/README.md`, `examples/run-example.sh`, 25 example contract checks; live operator walkthrough remains deferred |
| R67–R74 acceptance | partial | local fresh-domain, nine relay-negative scenarios, signed external challenge/receipt promotion and expiry, suppression/determinism paths, scoped agent API workflow, logical lease-expiry recovery, real partial-header/body inbound process-kill quarantine, real pre-response and post-DATA direct/relay worker process-kill quarantine, durable direct-MX fixture delivery, safe authenticated-relay fallback and ambiguous-DATA policy | public-listener relay receipt, live direct-delivery and full-agent gates incomplete |
| R75–R76 deliverables/DoD | incomplete | foundation only | `docs/PRODUCTION_READINESS.md` |

The shared-body portion of R42, R52 and R56 now has local executable evidence:
`tests/shared_blob_store.sh` races eight mixed-runtime writers, validates one
mode-0600 CAS object, rejects tenant confusion and tampering, proves two
submissions deduplicate safely and has an independent process materialize MIME.
`schemas/blob-store.schema.json` excludes paths/content. Global CAS retention,
PostgreSQL service metadata and multi-node load remain incomplete.

The PostgreSQL coordination boundary now also requires Kujo core's reusable
verified-TLS connector at commit `985454b`. `tests/postgres_cluster_tls.sh` and
`../kujo/tests/postgres_tls.sh` prove both runtimes against an independent
TLS-enabled PostgreSQL process and reject hostname mismatch, an untrusted CA,
plaintext fallback and unsafe CA material without reflecting credentials.
This closes database transport authentication for the separate coordination
profile; end-to-end service adoption and multi-node load remain incomplete.

The abuse-control portion of R45–R51 and R55 is now complete for the
single-node SQLite profile. Migration 38 seeds deterministic 5-minute/hourly
tenant, domain, destination and new-credential policies; authenticated HTTP
and SMTP charge the exact credential while local CLI submission still charges
tenant/domain/destination scopes. `tests/abuse_limits_integration.sh` proves
plan-hash-bound mutation, schema-valid discovery, two-process race safety,
per-destination isolation, uncharged API idempotent replay, HTTP 429 and SMTP
452 denial, pre-queue enforcement and content-free decision persistence in 46
assertions. `evidence/capability-gaps/sqlite-immediate-transaction-gap.kujo`
and Kujo's Rust test prove the reusable tracked immediate-transaction primitive.
PostgreSQL coordination now preserves typed quota-compatible scalar values and
tenant-bound queue references, but sustained multi-node abuse-control load
remains deferred until the complete submission path adopts the backend.

The single-node performance portion of R58 is now measured by
`tests/performance_load.sh`, `tests/load_client.py` and
`tests/performance_primitives.kujo`. The versioned report covers concurrent
HTTPS submission, inbound STARTTLS SMTP, durable queue lease/result transitions,
RSA-SHA256 DKIM signing, deterministic DNS planning, policy/retry decisions,
peak server RSS, database/raw-content growth and immutable event overhead. A
bounded eight-message/two-worker optimized-runtime profile is an executable
Spec/Eval gate preserved through Muzzle. Higher sustained and webhook load and
Linux/VPS profiles remain separate incomplete requirements.
`tests/postgres_cluster.sh` now proves locked migration, eight-process unique
leasing, drain, exact rolling configuration, atomic events and ambiguity-safe
recovery; it is coordination evidence, not a PostgreSQL multi-node throughput
or shared-body result.

## 2026-09-02 inbound SPF evidence update

R22–R26 and R32–R39 additionally include peer-bound pre-accept SPF and post-DATA RFC 9989 DMARC in `src/smtp_server.kujo`: live service DNS is bounded, offline DNS replay is double-gated, null reverse paths use HELO, SPF fail/permerror reject before RCPT, SPF temperror defers, and accepted normalized observations persist in `inbound_messages.authentication_json` plus immutable events. SPF expands the complete RFC 7208 macro vocabulary and transforms from real socket/envelope/session context, bounds forward-confirmed `%{p}`, supports required-but-discouraged PTR behavior and safely source-labels `exp` text. DMARC requires one safe From domain, performs bounded DNS Tree Walk discovery, distinguishes NXDOMAIN/NODATA, aligns SPF and every valid DKIM signature, and accepts/quarantines/rejects/defers before the final reply. Reject/defer remove the raw spool and retain body-free evidence. Evidence is `tests/auth_policy_test.kujo`, `tests/spf_evaluation_test.kujo`, `tests/spf_evaluation_integration.sh`, `tests/inbound_spf_preaccept.sh`, `tests/dmarc_test.kujo` and `tests/inbound_dmarc_enforcement.sh`.

## 2026-09-02 inbound DKIM evidence update

R22–R26 and R30 now additionally include deterministic inbound RSA-SHA256 DKIM verification in `src/dkim_verify.kujo` and `src/smtp_server.kujo`. Verification happens against the raw mode-0600 spool after bounded MIME header parsing and before the final SMTP `250`; live DNS is bounded and offline selector replay is explicitly gated. At most eight signatures and 64 signed headers are processed, From coverage is mandatory, repeated headers are selected bottom-up, partial-body `l=` signatures are denied, RSA keys must be 1024–4096 bits, and normalized observations contain fingerprints rather than DNS key/signature material. The body is streamed and canonicalized once per message rather than once per signature. One valid signature wins; failures remain observations for the still-incomplete DMARC policy gate. Each evaluation is also an immutable `email.dkim_observed` event. Evidence is `tests/dkim_test.kujo` (30 checks in VM and interpreter modes), `tests/dkim_test.sh` (3 independent OpenSSL checks plus 3 exact runtime-artifact comparisons) and `tests/inbound_dkim_verification.sh` (11 real TCP/TLS/persistence checks).

R22–R26 and R39–R44 now also include bounded post-receive transfer decoding and deterministic content policy. Kujo core commits `dc251ac` and `52aac34` add filesystem-read-gated fixed-memory identity/Base64/quoted-printable file-range decoding plus strict registered-charset conversion with separate raw and normalized UTF-8 identities. Email consumes a 32-byte raw prefix only inside `src/mime.kujo`, requests no normalized text prefix, never persists or returns either, rejects malformed/NUL/oversized text and quarantines executable/archive/opaque/embedded/attachment content pending a scanner verdict. Inbound SMTP advertises `8BITMIME`; unsupported binary CTE fails closed. Evidence is `tests/mime_transfer_decode.sh` (52 exact VM/interpreter/schema checks), `tests/mime_streaming_file.sh` (13 large/raw-range checks), `tests/inbound_mime_policy.sh` (20 independent TCP/STARTTLS/persistence checks), Kujo streaming charset tests (10 per runtime) and Kujo capability/runtime parity tests (3). The older table wording that lists post-receive decoding or legacy body conversion as deferred is superseded by this evidence.

## 2026-09-03 malware-scanner evidence update

R39–R44 and R51 now include a Kujo-native ClamAV `clamd` adapter and inbound
policy integration. It validates the private spool receipt, permits only a
loopback unauthenticated daemon, streams exact raw bytes in bounded INSTREAM
frames, bounds timeouts and replies, persists body/path-free normalized
results, releases only scanner-only clean quarantine, and fails every detection
or scanner error closed. Seventeen independent integration/security checks
cover clean, detected, executable, invalid response, unsafe mode, symlink,
remote endpoint and unavailable daemon behavior. Real current-signature ClamAV
deployment and supervision evidence remains a release blocker.

## 2026-09-03 external supervision evidence update

R06, R21, R45, R56, R57, R68 and R75 now include five hardened systemd
services, a target, service-account declaration, example non-secret environment
contract, versioned deployment manifest/schema, and a bounded drain helper.
HTTPS, inbound, submission, scheduler and webhook dispatch run unprivileged; only listeners gain
`CAP_NET_BIND_SERVICE`; writable state, address families, tasks, file
descriptors, restarts, startup rate, production gates and stop deadlines are
explicit. Stop applies the existing durable control-plane drain and waits for
the main PID. The webhook dispatcher receives no bind capability. Sixty focused
supervision checks and 43 webhook-service checks pass. Linux `systemd-analyze`, actual unit activation, reboot/restart storms and soak
remain release-environment evidence rather than inferred completion.

## 2026-09-03 supervised webhook-dispatcher evidence update

R21, R39–R45, R56 and R68 now include a gated single-node dispatcher that
orders due deliveries deterministically, starts at most 32 capability-restricted
Kujo children without ambient environment inheritance, validates bounded child
output, persists body-free health and obeys plan/apply pause/resume/drain state.
Independent concurrent HTTP fixtures validate four simultaneous signed requests.
A second fixture kills a child only after the receiver observes the signed
request; lease expiry then retries the same delivery identity and idempotency key
and reaches `DELIVERED`. Fourteen unit and 29 integration checks pass. Managed
signing-key rotation, sustained load and live public destinations remain release
gates.
