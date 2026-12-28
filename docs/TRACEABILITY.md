# Requirement traceability

## Concurrent SQLite startup

`tests/migrations.sh` opens one state directory from concurrent CLI processes
and checks that live and dangling symlinks and a directory in place of SQLite
sidecars are rejected before opening the database. Only filesystem inspection
is repeated. The CLI never replays a mutation to recover from this race.

## Local receipt retry demonstration

The [Email film and replay](../media/email/README.md) check that two identical local submissions with one order key return the same message ID and leave one queued item. The [recorded fields](../media/email/proof.json) cover local acceptance only.

## Kujo 1.11.0 preview verification

`tests/prepare_fuzz_snapshot.sh` restores Kujo 1.11.0's vendored search
dependencies for the standalone fuzz workspace. Both cold preparation and
timed Eval use the same source snapshot and native targets.

The [preview runtime checks](VERIFICATION.md#preview-runtime-and-clean-install) target the published 1.11.0 binary. The manifest minimum remains 1.10.0. CI verifies the Linux x64 archive checksum before running the local test suite. Manual full verification also exercises product Eval, native fuzzing, PackWrite and strict Spec validation.

## December 2026 security hardening

State privacy, credential lifecycle, SMTP deadlines and concurrent receipt
allocation are covered in the [audit ledger](audits/repository-hardening-2026-12-09.md).

## Local preview distribution

The message normalization and policy checks run in the Kujo VM and
interpreter. The independent Draft 2020-12 test covers the message submission
wire schema. The clean-install check uses Kennel's registry archive builder
and installer to exercise CLI initialization, migration status, MCP
self-check and discovery of the bundled Email Doctor profile. See
[preview verification](VERIFICATION.md#preview-runtime-and-clean-install).

## Local HTTP and MCP port defaults

The development API and MCP service default to 8082 and 8942, respectively.
A temporary state directory and scoped fixture credential verified both
loopback health routes without passing port flags. Explicit port overrides
and deployment service configuration remain supported.

## 2026-10-22 Node compatibility

R17–R21 retain their SDK contracts on Node 26.12.1. Client boundary and
reproducible packaging checks pass; the SDK remains dependency-free and
existing production gates remain open. R57–R58 fixture readiness now publishes
ports atomically; a deterministic empty-file observer regression and the
concurrent SMTP suite cover the fix. See
[verification evidence](../evidence/node-20261022/README.md).

## 2026-10-12 credential identity and SDK intake

Webhook completion now fences the acquired expiry as well as owner, tenant and
state. `tests/webhook_lease_test.kujo` and `tests/webhook_lease_integration.py`
cover reused owners, stale HTTP success/failure, preflight errors and valid
completion; `specs/webhook-lease-fencing.spec.json` retains that contract.

R45–R46 now bind every issued token byte through the existing full-token
fingerprint in SQLite and canonical PostgreSQL authentication. R17–R21 include
fragmentation-bounded TypeScript response storage and strict Python JSON
encoding/numeric-literal parity. Focused negatives and compatibility checks pass;
fresh full acceptance is tracked in
`docs/audits/repository-hardening-2026-10-12.md`. External gates remain open.

## 2026-09-26 shared CAS directory publication

R27, R42 and R45 now stage private tenant directories before atomic no-replace
publication. `tests/blob_directory_publication.sh` observes the production
module at filesystem boundaries and injects safe/unsafe competing winners in
both engines. The pre-fix permission invariant fails deterministically;
post-fix checks pass on the retained and source-pinned runtimes. The existing
eight-process CAS integration also checks every worker exit and retains failed
fixtures. Full verification passes 142/142 Eval; source-matched Linux Workcell
passes 27 top-level calls and 14 controlled children. Both binaries bind Kujo
`3efa60c`. Evidence is in `evidence/source-pinned-certification/`; prior
acceptance remains historical. No external gate is completed.

## 2026-09-25 SDK and finite scheduler hardening

R17–R21 and R62 now include constructor credential negatives in all three SDKs,
strict TypeScript UTF-8 response validation, retained custom-transport byte limits
and paired evidence for removing duplicate default-response encoding. R59 and
R67–R74 include a real SMTP regression for finite message budgets below the
concurrency ceiling: one delivery, two still queued, then normal completion and
the existing killed-child recovery checks. The Bash 3.2 crash-campaign startup
failure is corrected without changing its assertions or deadlines.
The restart-accounting regression uses actual supervised Kujo children and
production migrations: failed startup cannot recount prior work, genuine
generation progress remains counted, and a later child can recover. Both
engines produce identical output and valid service schemas. It runs in unit,
product Eval and network-disabled Workcell verification.
`specs/sdk-boundary-hardening.spec.json` and
`specs/scheduler-finite-budget.spec.json` define the slices; the existing product
Eval SDK and scheduler cases execute the strengthened tests. Acceptance now
requires SDK implementation hashes as well as test hashes.
The [dated audit](audits/repository-hardening-2026-09-25.md) records actual
verification status and failed attempts. No external gate is closed.

## 2026-09-12 authorized quarantine release

R45–R61 now include the dedicated `email:reputation:release` authority,
fresh-state plan hash, exact historical snapshot coverage, transactional
receipt/audit/event/reset and bounded replay contract. SQLite migration 41 and
PostgreSQL migration 9 retain release authority through backup and recovery.
The [release contract](QUARANTINE_RELEASE.md) defines upgrade restrictions;
the [continuation receipt](audits/quarantine-release-continuation.md) records
actual acceptance status and failed attempts. Regression tests include scoped
authorization negatives, concurrent replay, stale warmup rejection, late audit
rollback, real pre-commit worker death and populated restore. Workcell exercises
the production SQLite release path in both engines without network access.
`specs/quarantine-release.spec.json` and the two additive product Eval cases
track this slice. The new evidence gate binds accepted implementation hashes;
it does not replace the historical 140-case audit or close external gates.

## 2026-09-07 repository hardening

The [audit](audits/repository-hardening.md) and
[evidence index](../evidence/repository-hardening/README.md) bind quarantine
persistence to both SQLite and PostgreSQL stale-write tests; native HTTPS
routes to independent authorization requests; SDK failures to structured,
bounded projections and no-transport negatives; and migration 40 to populated
upgrade, rollback, concurrent startup, query-result and CAS-preservation tests.
`specs/repository-hardening.spec.json` defines the slice, and
`eval.repository-hardening.json` executes its focused regressions. Product
Eval also runs the policy/SDK suite and indexed-query migration.

## 2026-09-06 boundary hardening

The [current readiness assessment](PRODUCTION_READINESS.md) records verified
callback and Workcell results alongside final-verification status, bounded
review scope, performance limits and ten open external certification gates.

R07–R11 now include non-vacuous Fence/Workcell checks; R17–R21 include SDK
redirect and streaming bounds plus opt-in compact CLI JSON; R22–R31 include
probe challenge validation, malformed SMTP result rejection and HTTPS lease
admission. `tests/precert_fast.sh` and `eval.precert-hardening.json` execute
the focused regressions. [Evidence and limitations](../evidence/precert-hardening/README.md)
retain the historical imported-callback defect and all external gates.

The [runtime follow-up](../evidence/runtime-followup/README.md) supersedes that
callback blocker with Kujo `c3522a8` and eight dual-engine contracts. R17–R21
gain compact fixture byte budgets and Unicode blob identity; R22–R31 gain
stage-bound SMTP acceptance and RFC 6376 oversigning oracles; DNS approval and
receipt identities bind tenant, zone and execution profile. R07–R11 have an
actual isolated Workcell pass with integrity and cleanup verified. Product Eval
includes `tests/runtime_followup.sh`; `eval.runtime-followup.json` provides a
focused three-check suite. The uninterrupted final campaign at `d85a5ff` passes
all repository tests and 137/137 product Eval checks; the
[receipt](../evidence/runtime-followup/final-verification.json) binds binary and
source provenance. Forced HTTPS port reuse and inbound listener startup now
have reproduced fixture fixes without relaxed protocol or security assertions.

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
| R17–R21 typing/API/SDK/MCP/schemas | partial | message policy, authenticated loopback development API plus native bounded concurrent HTTPS submission/streaming-upload/trace/suppression/feedback and read-only control-plane API, canonical Kujo SDK, zero-runtime-dependency installable Python/TypeScript packages, deterministic package builder and digest receipt, runnable loopback MCP adapter for scoped send/trace/suppression/domain/reputation/queue/events/DNS-plan/Doctor using the same canonical API, public one-click route contract, webhook/delivery/provider-reporter schemas, OpenAPI and JSON schemas, and canonical two-node PostgreSQL HTTP acceptance using the unchanged API contract | 102 API, 49 feedback API, 22 webhook policy, 73 cross-language SDK, 25 byte-reproducible packaging/install/schema checks, 49 MCP runtime/security/pagination/tenant-isolation checks, 18 upload process-kill recovery, 36 concurrent HTTPS checks and `tests/postgres_cluster_http.sh`; live public deployment deferred |
| R22–R26 SMTP/TLS/DNS/host/routes | partial | versioned inbound/submission state, bounded IMF/MIME contracts, serial and concurrent STARTTLS/AUTH services, socket-derived admission, retained bounded DATA spooling, authenticated SMTP cluster acceptance, reply/signed serializer/source-bound client, direct/relay execution, MX routing/fallback, ambiguity quarantine, DNS desired/verify, MTA-STS and TLS readiness | Existing SMTP/MIME/delivery/DNS suites plus `tests/postgres_cluster_smtp_submission.sh` and the PostgreSQL scheduler gates, which prove shared acceptance and two-node authenticated delivery without duplicate attempts; live Internet evidence remains incomplete |
| R27–R31 queue/retry/Guard/warmup/feedback | partial | WAL and PostgreSQL queue leases/attempts, deterministic retry, immutable destination/kind signals, explicit Reputation Guard and warmup/IP-pool policy, normalized feedback inputs, supervised direct/relay scheduling, PostgreSQL-backed HTTP/SMTP admission and delivery outcomes, schema-v6 dynamic-policy authority, and schema-v8 DSN/ARF/unsubscribe/DMARC/TLS-RPT/provider mutation authority | Core/Guard/provider/scheduler suites plus two-node HTTP, SMTP acceptance, 32-message/two-node once-only scheduler delivery and `tests/postgres_cluster_feedback.sh`; live provider enrollment/interoperability, public readiness and production-scale load remain deferred |
| R32–R38 complaint/suppression/unsubscribe/auth | partial | bounded full-MIME DSN/complaint ARF/RFC 9991 retained-inbound ingestion with trusted aligned origin authentication, exact Yahoo CFL and operator-pinned Microsoft JMRP origins, TLS-RPT, exact RFC 9990 aggregate normalization/persistence, suppression and one-click policy, tenant managed HMAC key lifecycle with immutable per-link key binding, recursive RFC 7208 SPF including macros/PTR/exp, RFC 9989 enforcement, RSA-SHA256 DKIM signing and bounded inbound verification, selector lifecycle and signed SMTP wire | 54 feedback checks in both runtimes, 23 retained-inbound integration checks, 29 provider reporter checks, 30 managed unsubscribe checks plus SMTP rotation interoperability, 30 RFC 9990 checks in each runtime, 17 aggregate persistence checks and 16 RFC 9991 persistence checks plus 46 SPF policy, 36 evaluator, 11 CLI and 22 real SMTP-context checks; live provider enrollment and SPF authorization remain incomplete |
| R39–R44 hostile inbound/MIME/webhook/bounce/pools | partial | bounded SMTP session/DATA policy, raw-octet-safe loopback listener with receive-time private spooling, body-free file-range MIME transfer and registered-charset inspection with crash-artifact quarantine, bounded MIME/IMF parser including strict RFC 2231 filenames, exact-hash inbound/provider raw-evidence retention, durable tenant event-to-webhook routing, managed active/grace HMAC keys and dual signatures, timestamp/idempotency contract, SSRF/DNS-rebinding/redirect controls, deterministic retry/dead-letter, a bounded supervised webhook dispatcher and IP pools | 31 state, 31 listener interoperability/security, 26 streaming-DATA, 13 streaming-MIME, 38 spool-recovery, 31 evidence-retention, 52 transfer/charset-inspection, 20 inbound-content-policy, 9 relay-negative, 53 MIME adversarial/semantic checks in both runtimes, 25 independent MIME/schema checks, 22 webhook policy, 24 managed-key, 14 webhook-supervisor unit and 29 concurrent/control/killed-child integration checks, current-signature ClamAV, 20,500 repeated protocol assertions and 120-second native targets; public delivery and sustained public webhook traffic remain incomplete |
| R45–R51 tenancy/auth/models/events/trace/config | partial | shared tenant-bound bcrypt credential contract across HTTP/SMTP, scopes, revocation/expiry, sender authorization, immutable events and tenant-scoped body-free trace; immutable PostgreSQL control snapshots canonically authorize domains, credentials, send policies, DKIM identities, relay credential fingerprints and IP pools while exact node-local drift blocks API/SMTP/scheduler work; schemas v6-v8 own dynamic policy, service authority and feedback mutation | CLI/API/SMTP/cross-tenant suites plus `tests/postgres_cluster_control.sh`, `tests/postgres_cluster_http.sh`, `tests/postgres_cluster_smtp_submission.sh`, `tests/postgres_cluster_service.sh`, `tests/postgres_cluster_feedback.sh` and canonical scheduler gates; sustained multi-tenant load remains deferred |
| R52–R61 mutation/research/security/scale/lifecycle | partial | plan/apply DNS, send-limit policy, managed signing-key and provider-reporter lifecycles, DNS-pinned/no-redirect callback/provider transport, dated matrices, threat model, deterministic generated fuzz corpus, bounded native gzip/ZIP fuzzing, exact-hash artifact collection, tenant-partitioned filesystem and S3-compatible CAS backends, contiguous SQLite migrations, PostgreSQL schemas v5-v8, and identity-bound encrypted PostgreSQL metadata backup/empty-target restore with crash reconciliation | Existing fuzz/lifecycle/migration/CAS suites plus PostgreSQL control/HTTP/SMTP/scheduler/service/feedback gates, 64-message single-node load, 32-message two-node load, repeated dual-runtime protocol corpus, 120-second native targets, `tests/postgres_cluster_database_dr.sh` and live local Ubuntu systemd restart/reboot; continuous fuzz, live external-S3 certification, production capacity and production restore drills remain deferred |
| R62–R66 secrets/docs/local/replay/examples | partial | local state exclusion, docs, deterministic clock and provider cassettes, ten machine-discoverable offline example scenarios that reuse independently asserted acceptance fixtures and forcibly disable live transport | quickstart, `examples/README.md`, `examples/run-example.sh`, 25 example contract checks; live operator walkthrough remains deferred |
| R67–R74 acceptance | partial | local fresh-domain, nine relay-negative scenarios, signed external challenge/receipt promotion and expiry, suppression/determinism paths, scoped agent API workflow, logical lease-expiry recovery, real partial-header/body inbound process-kill quarantine, real pre-response and post-DATA direct/relay worker process-kill quarantine, durable direct-MX fixture delivery, safe authenticated-relay fallback and ambiguous-DATA policy | public-listener relay receipt, live direct-delivery and full-agent gates incomplete |
| R75–R76 deliverables/DoD | incomplete | broad Kujo-native v1 implementation and local evidence package complete; production certification remains fail-closed | `docs/IMPLEMENTATION_REPORT.md`, `evidence/INDEX.md`, `docs/PRODUCTION_READINESS.md`; public infrastructure/provider evidence is missing |

The shared-body portion of R42, R52 and R56 now has local executable evidence:
`tests/shared_blob_store.sh` races eight mixed-runtime writers, validates one
mode-0600 CAS object, rejects tenant confusion and tampering, proves two
submissions deduplicate safely and has an independent process materialize MIME.
`schemas/blob-store.schema.json` excludes paths/content. PostgreSQL schema v5
now coordinates exact CAS references, terminal release, zero-reference
collection and content backup/restore with body/path-free receipts.
Production object storage, PostgreSQL service metadata and multi-node load
remain incomplete.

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
PostgreSQL HTTP and SMTP acceptance use those exact snapshot-authorized policy
definitions for shared quota reservation and payload-bound free replay across
nodes. Scheduler admission rebuilds the same local snapshot before leasing;
dynamic reputation/warmup inputs use PostgreSQL schema v6 with atomic shared
capacity reservation. Service control/health/admission use PostgreSQL schema v7
with exact configuration and plan-hash authority. Feedback mutation uses schema v8. Sustained
multi-node abuse-control load remain deferred.

The single-node performance portion of R58 is measured by
`tests/performance_load.sh`, `tests/load_client.py` and
`tests/performance_primitives.kujo`. The versioned report covers concurrent
HTTPS submission, inbound STARTTLS SMTP, durable queue lease/result transitions,
RSA-SHA256 DKIM signing, deterministic DNS planning, policy/retry decisions,
peak server RSS, database/raw-content growth and immutable event overhead. The
current 64-message/four-worker optimized-runtime profile and 32-message/two-node
PostgreSQL scheduler race are executable Spec/Eval gates retained through
Muzzle. Both pass without request errors or duplicate attempts. The measured
0.130 HTTPS messages/s and 68.6-second p95 remain unacceptable for production;
medium/high-volume, public webhook and production-host profiles remain
incomplete.
`tests/postgres_cluster.sh` proves locked migration, eight-process unique
leasing, drain, exact rolling configuration, atomic events and ambiguity-safe
recovery. `tests/postgres_cluster_control.sh` proves immutable canonical control
snapshots, exact node drift detection, revocation and DKIM public/private
identity. HTTP, SMTP and scheduler gates exercise that authority in their real
service paths. The later 32-message campaign is a bounded sustained correctness
result, not a production PostgreSQL throughput claim.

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

## 2026-09-05 current-signature ClamAV evidence update

R34, R36, R51 and R69 now additionally include a real ClamAV 1.5.4 process
using official CVD databases whose embedded signatures pass `sigtool`
verification and whose daily set is less than 48 hours old. A loopback-only
daemon with explicit stream, scan, file, time, recursion, file-count, queue and
worker ceilings returns identical body/path-free clean and EICAR decisions in
Kujo VM and interpreter modes. Focused Eval passes 7/7 and Muzzle exits 0 in
25,185 ms. The preceding historical blocker is superseded for local
interoperability. Automatic signature-refresh recovery and production-host
resource soak remain open; Email's five units separately pass local Ubuntu
systemd activation/restart/reboot.

## 2026-09-03 external supervision evidence update

R06, R21, R45, R56, R57, R68 and R75 now include five hardened systemd
services, a target, service-account declaration, example non-secret environment
contract, versioned deployment manifest/schema, and a bounded drain helper.
HTTPS, inbound, submission, scheduler and webhook dispatch run unprivileged; only listeners gain
`CAP_NET_BIND_SERVICE`; writable state, address families, tasks, file
descriptors, restarts, startup rate, production gates and stop deadlines are
explicit. Stop applies the existing durable control-plane drain and waits for
the main PID. The webhook dispatcher receives no bind capability. Sixty focused
supervision checks and 43 webhook-service checks pass. A local x86-64 Ubuntu
24.04 VM now passes `systemd-analyze verify`, activation of all five units,
unprivileged identity and working-directory checks, loopback listener checks, a
130-second soak, automatic recovery after forced webhook `SIGKILL`, and enabled-
service recovery after VM stop/start. See `evidence/systemd-live/` and Muzzle
run `systemd-live-certification-1788655247505-b09b37d992454239bf14b8d9ab60ff05`.
Public production-host activation remains a separate release-environment gate.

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

## Email overview film

The [local replay](../media/overview/replay.mjs) checks initialization, MCP discovery, idempotency, suppression, trace privacy, simulated throttling and a failing readiness report against [selected results](../media/overview/proof.json). The [chapter guide](../media/overview/README.md) distinguishes CLI evidence from documented security features.
