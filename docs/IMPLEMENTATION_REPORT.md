# Kujo Email v1 implementation report

Current assessment (2026-09-07): see [repository audit](audits/repository-hardening.md)
and [production readiness](PRODUCTION_READINESS.md). Implementation c8aad0b:
15 fixes, full product Eval 140/140, focused Eval 3/3, staged verification and
isolated Workcell pass. Ten external gates and the supported quarantine-release
contract remain open. Older counts below are historical evidence.

## Executive verdict

The 2026-09-06 [runtime follow-up](../evidence/runtime-followup/README.md)
supersedes the prior callback blocker: the runtime fix is pushed and isolated
Workcell verification passes. Further DNS, SMTP, Unicode storage and DKIM
correctness fixes have regression evidence. Uninterrupted final verification at
`d85a5ff` passes all repository tests, 137/137 product Eval checks, PackWrite and
strict product Spec. The ledger records binary provenance and bounded
manual-review scope; it does not claim exhaustive defect
absence or production capacity. All external certification gates remain open.

An evidence-backed Kujo-native foundation was built and pushed to `kujolang/email`. It is deliberately local-only and **not production-ready**. The full mandate remains the target contract; difficult unimplemented protocol/security work is explicit rather than silently deferred.

The final 2026-09-05 local-hardening slice adds Kujo core's explicit
externally-supervised service mode at commit `2c9c9d8`. The Email launcher uses
it only for five recognized daemon commands; ordinary Kujo programs retain the
fail-closed 120-second scheduler deadline. A schema-valid sustained campaign
passes 64 HTTPS submissions and 64 inbound STARTTLS sessions at concurrency
four, 32 exactly-once deliveries across two PostgreSQL scheduler nodes, 20,500
dual-runtime protocol assertions, and 120 seconds for each of two native
decompression fuzz targets with no crash artifacts. Focused Eval passes 12/12.
The measured HTTPS rate is only 0.130 messages/s with 68.6-second p95 latency,
so production capacity remains explicitly unclaimed.

All five hardened systemd units also pass live local activation in an x86-64
Ubuntu 24.04 VM. The evidence verifies unprivileged identity, installed working
directory, loopback listeners, a 130-second soak, automatic recovery after a
forced webhook-service `SIGKILL`, and recovery after VM stop/start. This closes
local Linux activation/restart/reboot. It does not close public-host, DNS/PTR,
provider, external object-storage or Internet-delivery certification.

The 2026-09-04 abuse-control slice adds versioned conservative credential,
tenant, sending-domain and independent destination-domain recipient windows to
CLI, HTTP API and SMTP AUTH submission. Reservations are atomic across
concurrent SQLite workers, idempotent replay is uncharged, and every denial has
a stable scope, retry interval and body-free evidence reference. Operators get
deterministic `limit list|decisions|set|remove` plan/apply contracts. Migration
38 and 46 focused integration assertions pass. Kujo core gained the smallest
reusable missing primitive, `db_begin_immediate` (Kujo commit `a3be841`), instead of hiding the
concurrency property in Email-specific Rust.

The 2026-09-04 SPF slice adds complete RFC 7208 macro transforms, exact IPv4
and IPv6 expansion vectors, bounded forward-confirmed `%{p}`, interoperable
PTR evaluation, safe publisher `exp` text and actual SMTP sender/HELO/receiver/
time context. It adds 46 static-policy checks, 36 evaluator checks, 11 CLI
checks and 22 real TCP/STARTTLS context checks. Kujo core commit `fe67c72`
provides the reusable fully expanded IP literal needed for IPv6 nibble form.
This paragraph supersedes older “SPF macros incomplete” wording below; only
live public authorization evidence remains incomplete for this SPF slice.

The 2026-09-04 SMTPUTF8 boundary slice makes the optional extension explicitly
unsupported and fail-closed. EHLO never advertises it; internationalized MAIL
and RCPT paths receive RFC 6531 `550/553 5.6.7` responses; canonical
submission and both outbound serializers reject internationalized envelope
addresses before persistence or delivery. The evidence comprises 41 state,
28 message, 35 serializer and 31 independent TCP checks. Full SMTPUTF8 and RFC
6532 header transport remain explicitly deferred and are not claimed.

The 2026-09-04 IMF slice adds a bounded Kujo-native RFC 5322/RFC 6854/RFC 2047
module and integrates it into submission, MIME, DMARC and outbound SMTP.
Modern mailbox and mixed-group lists, Date, Message-ID lists, required root
fields, conditional Sender, encoded-word contexts, 76-octet folding and
case-preserved local parts now have 47 IMF, 53 MIME, 35 SMTP and 17 independent
Python checks. Migration 36 records the case-preserving contract and two real
concurrent starters serialize under a bounded busy window. Complete obsolete
syntax, resent/trace semantics and broad legacy charset conversion remain
explicitly partial.

The 2026-09-04 RFC 2231 follow-up adds strict registered-charset decoding to
RFC 2047 encoded words and MIME parameters. Kujo core commit `9c59c84` supplies
the reusable bounded no-replacement decoder after a committed minimal gap
reproducer proved the primitive absent. Email reconstructs continued
parameters by index, preserves charset/language provenance, refuses malformed,
duplicate, gapped or ambiguous forms, and re-applies filename safety after
decoding. Kujo core commit `52aac34` then adds fixed-memory strict transfer and
registered-charset conversion for file ranges. Text leaves persist separate raw
and normalized UTF-8 size/hash facts with no content prefix, accept valid legacy
charsets and reject malformed sequences, NUL and expansion beyond policy.
Forty-seven IMF and 53 MIME assertions pass in both runtimes; 14 IMF, 25 MIME,
52 focused transfer/charset and 20 independent inbound checks pass.

## What was built

- PackWrite execution package preserving R01–R76 and six bounded phases.
- Loop Engineering configuration and three recorded iterations.
- Deterministic Kujo core for message policy, versioned inbound/submission SMTP state and relay denial, retry jitter, provider grouping, DNS desired/live verification state, immutable direct/relay route plans, implicit/null MX semantics, ambiguous-acceptance quarantine, TLS host readiness, suppression decisions, Reputation Guard transitions and Doctor readiness.
- SQLite/WAL local state for domains, idempotent messages, queue entries, immutable delivery attempts, suppressions, scoped API credentials, schema migrations and immutable sequenced events.
- Agent-first JSON CLI plus a loopback HTTP API for preflight-authorized streaming blob upload, scoped submission, tenant-scoped trace and suppression checks.
- OpenAPI 3.1, JSON Schemas, MCP scope manifest, Spec and Eval contracts.
- Dated primary-source provider matrix, RFC matrix, threat/abuse model, capability-gap report, architecture, data model, operations, migration, performance, dependency, Triple-Win, traceability and readiness documents.
- Muzzle, Fence and no-network Workcell verification configuration.

## Architecture and repositories

`kujolang/email`, `kujolang/kujo` and `kujolang/workcell` changed. In addition
to the reusable capabilities catalogued in `docs/KUJO_CAPABILITY_GAPS.md`, Kujo
core commit `2c9c9d8` adds explicit no-deadline scheduling for trusted,
externally supervised long-lived services while retaining the finite default.
Workcell commits `6ec2c9d` and `0f8a806` canonicalize existing host workspace
mounts and document macOS shared-temp requirements discovered while isolating
hostile Email fixtures. Control-plane tables and data-plane policy share
canonical event/reason contracts. Live transport remains disabled by default.
It can satisfy the open-relay gate only with a fresh immutable RSA-signed
receipt from an operator-pinned external probe; no real public-listener receipt
is claimed.

## Kujo and external components

Core implementation is Kujo (`src/*.kujo`). Bash is limited to launch/test/evidence wrappers. SQLite is accessed through Kujo builtins. No MTA is embedded. The malware boundary is a Kujo-native, bounded ClamAV `clamd` INSTREAM client; ClamAV remains an optional separately installed/supervised GPL-2.0 process because Email must not implement its own antivirus engine. External provider/DNS/relay/feedback components remain narrow adapters.

## Surfaces

SMTP submission supports both STARTTLS and RFC 8314 implicit TLS. The latter
defaults to port 465, establishes TLS before the greeting, omits STARTTLS from
the already-secure EHLO capabilities, requires the same scoped AUTH contract,
and contains malformed handshakes without terminating the listener.

CLI, authenticated loopback HTTP API, native bounded concurrent HTTPS API, serial fixture listeners and explicitly enabled bounded concurrent STARTTLS inbound/authenticated-submission services and schemas are implemented. The concurrent services use at most 128 Kujo workers, isolated SQLite/WAL connections, socket-derived per-IP active/rate admission, expiring crash-safe leases and deterministic result envelopes; bounded `parallel_map` worker dispatch preserves simultaneous API/upload requests, inbound persistence, authenticated submission queueing and connection-limit denial under Kujo's single shared async scheduler. The HTTPS profile additionally proves strict HTTP/1.1 framing, TLS 1.2+, certificate reload, timeout policy, plan/apply drain/resume and process-kill lease recovery. The API exposes dedicated tenant-bound routes for canonical bounded DSN/ARF/TLS-RPT/DMARC feedback and for 1..20 MiB raw attachment uploads. Blob credentials, headers and declared size are checked before body intake; fixed-memory private spooling, exact hashes, atomic no-replace publication, payload-bound replay, single-submission consumption and aged interruption recovery preserve content/path privacy. SMTP submission interoperates with PLAIN/LOGIN clients over TLS, reuses scoped credentials, enforces tenant sender identity and suppression, and queues bounded one-recipient transactional text messages. A runnable loopback MCP adapter exposes the canonical scoped send, body-free trace and suppression contracts using a dedicated owner-only credential; 28 integration checks cover discovery, malformed and oversized requests, scope denial, tenant isolation and secret-free output. A canonical Kujo SDK plus maintained zero-dependency Python and TypeScript clients share submission, streaming-upload and trace contracts and pass 73 checks, including real Kujo VM loopback upload and submission calls. Live public SMTP/HTTPS evidence, provider-origin adapters and broader MCP control-plane tools remain incomplete.

Canonical diagnostics are integrated as the sole `kujo doctor email` command through the distributed Email workflow pack. The profile forwards `--deep`, preserves explicit readiness and production-send fields in the canonical report, validates against `schemas/doctor-profile.schema.json`, and uses an engine-enforced immutable read-only SQLite connection. Tests prove the state file set and hashes are unchanged, machine output exceeds the ordinary probe ceiling safely, and pack discovery works outside the repository through `KUJO_PACK_PATH`.

Kujo core commit `12b07f2` supplies the reusable Doctor composition and immutable SQLite primitives. Its full Rust suite, targeted CLI/security/standard-library contracts, and 147/147 VM plus 147/147 dual fixture sweeps pass.

## Doctor, reputation and suppression

Doctor emits explicit states and blocks production on TLS/DNS/DKIM/readiness. Email exposes live `dns verify` and implicit-TLS `host check` commands backed by Kujo core, while the canonical Doctor profile reads their durable observations without mutation. Direct orchestration of the remaining live network, provider, and authentication probes is still incomplete.

Reputation Guard now normalizes acceptance/complaint/bounce/deferral/velocity inputs, preserves freshness, emits all deterministic reason codes, applies NEW/WARMING/WATCH/THROTTLED/DEGRADED/QUARANTINED rate and concurrency ceilings, requires manual quarantine release, and recovers conservatively only after healthy windows. Warmup advances at most twofold under stricter health thresholds and regresses immediately. An immutable deduplicated signal ledger records delivery attempts/outcomes, permanent DSNs, ARF complaints and owned-source DMARC authentication failures by tenant, sending domain, destination group and message kind. `reputation evaluate-observed` deterministically bounds windows to 31 days, exposes capped evidence facts, calculates prior volume and healthy windows, persists scoped snapshots only with `--apply`, and leaves the global domain state unchanged for destination/kind-specific decisions. Queue leasing selects the latest applicable scoped snapshot, so a Google quarantine does not halt Yahoo traffic. CLI plan/apply also persists warmup state and tenant-scoped IP pools with validated addresses and deterministic domain/kind/criticality/priority assignment. Message acceptance records the selected pool and immutable route event; queue leasing enforces quarantine, hourly rate, concurrency and warmup ceilings with stable deferral evidence. `ip-pool verify` records separate active local-bind and public-routability facts, and direct delivery repeats the bind proof immediately before execution. The selected active address is bound to the actual outbound TCP socket and independently observed in signed SMTP fixtures. A bounded single-node scheduler now executes this policy through supervised capability-restricted Kujo children with durable heartbeat/restart evidence and explicit pause/resume/drain control. Yahoo/Microsoft provider APIs, multi-node scheduling, sustained load, and external deployment supervision remain incomplete.

The final sentence in the preceding Reputation Guard paragraph is superseded:
PostgreSQL-backed multi-node scheduling now passes a 32-message/two-node once-
only campaign, and all five units pass local Ubuntu systemd supervision. Live
provider enrollments, public deployment and production-scale load remain
incomplete.

Suppression is enforced before queue insertion. Hard-bounce feedback creates a suppression; a second send is rejected with stable evidence. Complaint and unsubscribe paths create scoped suppression. Marketing/subscription acceptance derives a recipient/message-bound HMAC capability URL from a tenant managed key; the RFC 8058 headers and human-readable URL are DKIM-signed and independently observed on SMTP wire, and the exact bounded POST creates immediate idempotent suppression plus trace events without returning recipient data. Accepted links bind the exact key identifier, remain reproducible after active-key rotation, and block grace-key retirement while queue work references them. Public HTTPS deployment remains incomplete. HTTP suppression checks are tenant-scoped. Removal requires the dedicated `email:suppression:remove` scope and a bounded audit reason, denies ordinary send credentials, atomically records immutable actor/action/target/reason evidence and is non-mutating on replay.

Bounded DSN, ARF and RFC 9991 failure reports can be ingested from files, the scoped HTTP API, or retained inbound SMTP evidence. The retained-inbound path validates the complete 4 MiB-capped `multipart/report` structure and part order, source file mode/size/hash, tenant binding, null DSN return path and persisted aligned DMARC/DKIM/SPF authentication before reusing the canonical transaction. Ingestion derives evidence identity from the machine report hash, binds message and recipient (or recipient hash) before mutation, applies suppression and queue/message state in one transaction, emits immutable events, stores private evidence, and is idempotent on replay. Complaint machine output and listings retain only the recipient hash. Public reporter-specific origin adapters remain incomplete.

Bounded RFC 8460 JSON reports can also be normalized into immutable TLS report summaries and failure details through the same local file or scoped HTTP transaction. Twenty parser checks and 19 persistence checks cover stable identities, identity-conflict rejection, forward-compatible result types, tenant-domain binding, idempotency and mode-0600 raw evidence. The loopback route is authenticated but not yet a public provider endpoint or automated Reputation Guard input.

DMARC policy enforcement follows RFC 9989 with bounded DNS Tree Walk discovery and deterministic terminal policy. Aggregate reports use Kujo core's bounded namespace-aware XML primitive plus safe gzip/exact-single-file ZIP extraction and immutable tenant-bound persistence. Thirty parser checks in each runtime, 17 persistence checks and 33 compressed-artifact checks cover the RFC 9990 namespace, schema ordering/cardinality, current fields, dispositions, reasons, identifiers, authentication results, extensions, resource denial, deterministic identity and mode-0600 evidence. RFC 9991 failure reports require exact ARF authentication/alignment fields and conditional evidence; the expanded 54-check feedback suite plus retained-inbound integration prove full-MIME extraction, duplicate-field/parameter/terminator denial, tenant binding, authenticated origin, replay, privacy and that authentication failure never creates complaint suppression. Public mailbox/provider-specific trust adapters remain incomplete.

## Inbound, delivery and scale

The older paragraph below that lists complete submission/MIME shapes as
incomplete is superseded by the outbound submission evidence above. Retained
artifact collection is complete at the single-node filesystem boundary for
outbound content, expired uploads, interrupted HTTP spools, inbound SMTP raw
messages, normalized feedback, DMARC/TLS reports and provider observations.
Fresh provider evidence is retained and normalized metadata survives raw-content
deletion.

Exact RFC 9990 namespace/schema normalization and RFC 9991 failure-report normalization, persistence, API/CLI routing and authenticated retained-inbound MIME extraction pass the evidence linked in `evidence/INDEX.md`. Public provider-specific origin policy remains incomplete.

SMTP sequencing, sender identity and relay authorization are explicit deterministic logic across inbound and submission modes. The state contract enforces command/recipient/DATA/MAIL-parameter bounds, STARTTLS/AUTH ordering, post-upgrade reset and local-domain-only unauthenticated delivery; 31 state checks and a separate nine-scenario open-relay matrix pass. A standalone Kujo external probe runs those nine cases over fresh bounded sessions and never sends `DATA`; the control plane issues one-hour exact-bound challenges, pins/revokes RSA probe identities, verifies canonical signatures, stores immutable mode-0600 receipts, and requires fresh evidence in Doctor and both live transports. Eight receipt assertions and 44 integration checks cover plan/apply, independent Python SMTP interoperability, public-source enforcement, tamper/conflict/expiry/tenant denial and key revocation. Serial fixture profiles plus bounded concurrent service profiles connect this contract to real TCP/STARTTLS, socket peer identity and explicit timeouts. Each concurrent worker owns a SQLite/WAL connection; global concurrency is capped, per-IP active/rate admission is serialized through expiring leases/observations, and service execution is opt-in. Twenty-seven independent checks prove simultaneous inbound persistence, simultaneous authenticated submission queueing and deterministic 421 limit denial. DATA is received line-by-line through Kujo core commit `6f5b487` into a retained, capped private spool; publication is no-overwrite mode 0600 with incremental size/SHA-256/durability facts. Twenty independent checks observe more than 4 MiB on the temporary inode before the terminator while the final path is absent, then verify exact content, line-limit rejection, dot unstuffing and pipelined command preservation. Thirty-eight recovery checks prove byte-identical repeated read-only age/reference plans, explicit quarantine apply, symlink-directory denial, idempotency and reconciliation across a process-kill boundary between rename and database completion. The inbound path persists mode-0600 raw evidence plus body-free MIME metadata/events and separately passes 26 `smtplib` checks including external-relay and cross-tenant transaction rejection. Submission strictly handles AUTH PLAIN/LOGIN over TLS, scoped/expired/revoked bcrypt credentials, tenant sender authorization, suppression-first queueing and secret-free receipts; it separately passes 35 interoperability/security checks and accepts only one-recipient transactional `text/plain` messages. Post-receive MIME metadata uses bounded file ranges, raw arbitrary-octet framing, per-connection certificate reload and peer-bound SPF/DKIM/DMARC authentication. Kujo core's bounded file-range decoder supplies identity/Base64/quoted-printable transfer decoding and content policy quarantines scanner-dependent attachments. The Kujo MIME parser has 19 deterministic/adversarial checks covering multipart structure, folded and flooded headers, nesting/part limits, duplicate security headers, unsupported encodings and unsafe filenames while returning body-free hashes. DSN/ARF normalization has 23 checks for multi-recipient classification, enhanced statuses, required/duplicate fields, privacy hashing and IPv4/IPv6 validation. SPF/DMARC policy analysis has 40 checks, and RFC 9989 discovery/enforcement has 27 checks in each runtime plus 13 independent TCP/TLS/persistence checks covering bounded Tree Walk discovery, NXDOMAIN/NODATA, policy inheritance/test mode, strict/relaxed alignment and accept/quarantine/reject/defer outcomes. A bounded Kujo SMTP client is independently tested over verified STARTTLS, refuses capability downgrade and binds the source address selected by an active IP pool. Its separate relay entry point requires verified STARTTLS plus advertised AUTH LOGIN, authenticates before `MAIL FROM`, preserves source binding and omits credentials from results. Tenant-bound relay configuration is durable and plan/apply controlled. It requires an exact owner-only, non-symlink credential JSON file and exposes only opaque references. Immutable route plans normalize and deterministically order MX targets, implement implicit and null MX behavior, consume configured relay references, and forbid retry after ambiguous DATA completion. Direct-MX and authenticated-relay execution are connected to leased queue state behind a disabled-by-default live gate. They record `STARTED` before network I/O, atomically persist outcome/attempt/queue/trace/suppression state, and quarantine ambiguous DATA or interrupted execution instead of retrying. Direct delivery advances among MX candidates only on safe pre-DATA failures and can use an explicitly configured authenticated relay only after direct exhaustion; permanent replies never fall back. Seventy-three interoperability checks cover direct delivery, public-source denial, source-bind revalidation and credential-secret-free direct-to-relay fallback; fifteen independent direct/relay process-kill checks pass. Kujo-native relaxed DKIM canonicalization and RSA-SHA256 signing pass internal and independent OpenSSL verification. Selector rotation enforces mode-0600 private files, exact DNS publication verification, activation/grace ordering and audited retirement; delivery refuses a missing/ambiguous active selector and the independent SMTP fixture observes the DKIM header on wire. The opt-in scheduler supervises up to 32 untrusted Kujo delivery children, selects the most-specific destination/message-kind policy, preserves durable quotas across restarts, exposes body-free worker health, and supports explicit pause/resume/drain.

Durable signed webhook routing now has a gated single-node supervisor: tenant events enqueue idempotent deliveries; managed mode-0600 keys produce canonical HMAC payloads; bounded grace windows dual-sign with independently identified active and previous keys; leases, deterministic retries and dead-letter state persist; DNS pinning, no redirects, private-destination denial and a 64 KiB response ceiling close the tested SSRF paths; bounded capability-restricted children deliver concurrently; and persistent health plus plan/apply pause/resume/drain control replace manual loops. Fourteen unit, 29 service integration/crash and 24 managed-key checks include simultaneous signed requests, independently verified dual signatures and a child killed after receiver observation followed by same-identity lease-expiry retry. Public provider-origin feedback adapters, live SPF authorization proof, DKIM live lifecycle proof, live delivery evidence, current-signature scanner deployment and sustained webhook load remain incomplete. Production readiness remains denied.

The current-signature scanner limitation in the preceding historical summary
is superseded for local interoperability. Real ClamAV 1.5.4 clean/EICAR scans,
official CVD signature verification, a 48-hour freshness ceiling, explicit
resource limits and VM/interpreter parity pass. Linux deployment supervision
and signature-refresh soak remain incomplete, so production readiness remains
denied.

SQLite/WAL and transactional submission are implemented. Exact contiguous
migration history through version 40 is validated on startup; pending work runs
under one `BEGIN IMMEDIATE` transaction, concurrent migrators serialize through
a bounded busy window, and deterministic fault injection proves rollback
preserves queue, suppression and reputation data before an exact restart.
Migration 35 imports legacy webhook references into the managed-key model
atomically and adds immutable unsubscribe key references; migration 36 records
case-preserving RFC address identity, migration 37 adds provider reporter-origin
policy, migration 38 atomically seeds abuse-limit policy, and migration 39 adds
backend/reference metadata plus safe duplicate content paths for the optional
shared-filesystem CAS. A stable `migration status` schema plus VM/interpreter
legacy-reader parity are tested. Atomic single-node worker leases, result
application, immutable execution/attempt evidence, expired-lease logical
recovery and real process-kill quarantine for direct and relay delivery are
tested. Interrupted executions and ambiguous DATA outcomes fail closed to
quarantine. Terminal outbound blobs, MIME bodies and wires, expired available
uploads, aged interrupted HTTP spools, inbound SMTP raw messages and
provider/report evidence have bounded exact-hash plan/apply collection with
durable content-free receipts; active queue artifacts and fresh provider
observations remain retained. The PostgreSQL coordination profile proves locked
migration, eight-process `SKIP LOCKED` claims, node drain, exact rolling
configuration compatibility, shared-CAS materialization, transactional events
and ambiguity-safe recovery. PostgreSQL plus shared CAS provide canonical
two-node HTTP and authenticated SMTP acceptance with payload-bound idempotency,
shared quota/suppression gates and cross-node trace/queue projections. Two
independent outbound scheduler nodes split eight messages into eight unique
authenticated delivery executions and commit normalized attempts/results,
including hard-bounce suppression and deterministic deferral. Immutable control
snapshots authorize domains, scoped credentials, send-limit policies, DKIM
public identities, relay credential fingerprints and IP pools. PostgreSQL
schema v5 now coordinates shared-CAS references, grace-bounded orphan recovery,
collection and verified content backup/restore. The Kujo-native S3-compatible
adapter preserves these contracts with streaming SigV4 operations and bounded
remote inventory. HA remains unclaimed because live external-store
certification and sustained failover/load evidence are absent.
Schema v6 makes dynamic Reputation Guard and warmup policy
PostgreSQL-authoritative, including atomic multi-node capacity reservation,
provider observations and immutable shared signals.

The later bounded MIME slice supersedes the earlier transfer-decoding limitation in the paragraph above. Kujo core commit `dc251ac` supplies fixed-memory strict identity/Base64/quoted-printable file-range decoding with output/line/prefix bounds and body-free hashes/UTF-8 facts. Email now validates ASCII/UTF-8 claims, rejects malformed encoding, binary CTE without BINARYMIME and text NUL, classifies common executable/archive/PDF/image signatures, and quarantines unsafe or scanner-dependent content before the final SMTP reply. Thirty-eight VM/interpreter/schema checks, 13 large file-range checks and 17 TCP/TLS/persistence checks cover deterministic decoded hashes, aggregate bounds/facts, encoded-line ceilings, malformed inputs, inbound `8BITMIME`, quarantine, rejection and absence of body/prefix data. This is deterministic pre-screening, not antivirus; a mature scanner adapter remains incomplete.

The earlier canonical-service limitation is superseded for authenticated SMTP
submission, outbound delivery and service operations: nodes converge on the
PostgreSQL/CAS acceptance identity, queue leases, network boundaries, attempts,
results and event state. Immutable control snapshots, dynamic reputation/
warmup state and schema-v7 control generations, health and admission leases are
PostgreSQL-authoritative. Schema v8 also makes feedback mutation authoritative.

PostgreSQL schema v6 adds immutable destination/message-kind reputation
snapshots, warmup states/evaluations, normalized provider observations,
delivery/feedback signals and guard decisions. Each canonical scheduler lease
must atomically reserve rate/concurrency capacity under a tenant/domain advisory
lock before the network boundary. Defer, result and recovery transitions clear
the reservation. Independent tests prove an exact one-winner concurrency race,
rate enforcement from shared attempts, provider-driven Google/Microsoft
quarantine, idempotent complaint facts, local SQLite poisoning resistance and
a bounded 32-message/two-node scheduler campaign with zero duplicate attempts.
Machine status is governed by
`schemas/cluster-reputation-status.schema.json` and
`schemas/cluster-warmup-status.schema.json`.

PostgreSQL schema v7 adds shared controls for scheduler, SMTP inbound/
submission, HTTPS and webhook services. Registration preserves an existing
pause/drain, changes require a deterministic plan hash plus expected generation,
heartbeats are keyed by service/node/worker with explicit expiry, and SMTP/HTTPS
per-peer concurrency/rate admission is atomic across nodes. Status is governed
by `schemas/cluster-service-status.schema.json`; the focused fixture and real
one-/two-node scheduler services provide evidence. Kujo commit `fe68318`
resolved the generic nested-runtime PostgreSQL boundary exposed by this slice.
Focused Eval passed 6/6 in 184,740 ms and Muzzle passed in 187,182 ms; RunLedger
receipt `2026-09-05-gpt-5-implement-postgresql-authoritative-service-control-and-health-for-kujo-email-cluster-services-001`
records the passing slice.

PostgreSQL schema v8 adds canonical feedback artifacts, DSN bounces, ARF
complaints, DMARC aggregate/failure reports, TLS-RPT and one-click unsubscribe
actions. These mutations atomically update shared suppression, queue/recipient
state, immutable events and Reputation Guard signals. Provider observations
retain bounded raw input in shared CAS rather than node-local state. Dedicated
PostgreSQL references keep those artifacts in deterministic retention, content
backup and restore until expiry. The two-node fixture proves concurrent
idempotency, cross-node rejection,
cross-tenant denial, poisoned-local-state independence and schema-valid
body/secret-free status.

## Standards and providers

RFC/provider status is in `docs/RFC_MATRIX.md` and `docs/PROVIDER_REQUIREMENTS_2026-08-31.md`. Only partial behaviors backed by tests are marked partial. No full RFC compliance claim is made.

## Security, fuzz and performance

Threat/abuse models, relay-negative logic, fail-closed policy, hashed/tenant-bound/revocable scoped credentials, bounded HTTP requests, sender-domain enforcement, disabled-by-default live transport, security limits and an isolated no-network Workcell policy-fixture test exist. Webhook SSRF, DNS-rebinding mitigation, redirect refusal, signature/replay, bounded-response, retry and inbound-route fixtures pass. Direct and relay worker process-kill recovery passes both before MAIL acknowledgement and after the independent fixture has received complete DATA but before its final acceptance reply; the latter preserves one interrupted execution, no completed attempt and no blind replay. Real inbound kills during partial headers and a multi-line body retain bounded mode-0600 spools with no accepted row, then require exact recovery quarantine. The bounded native HTTPS profile passes simultaneous API/upload requests, strict parser cases, slow-header and absolute session-deadline enforcement against trickle traffic, TLS 1.2+ enforcement, certificate reload/mismatch refusal, per-IP active/rate denial, durable drain/resume and expired lease recovery after a process kill. The bounded XML primitive completed 6,213 AddressSanitizer/libFuzzer executions in 21 seconds with 2,586 edges, 4,659 features, 432 MiB peak RSS and no crash, timeout or OOM artifact. Native binary coverage-guided targets now also exercise the bounded gzip and single-file ZIP decompression primitives with arbitrary bytes, reviewed valid-path seeds, 64 KiB input ceilings and 256 KiB expanded-output ceilings; the evidence runs produced no crash, timeout or OOM artifact. Sustained fuzz soak and load benchmarks are incomplete. No performance number or enterprise scale claim is made.

The final two sentences above are superseded by the sustained campaign: five
VM and five interpreter protocol-corpus runs agree across 20,500 assertions,
both native decompression targets run for 120 seconds without crash artifacts,
and the bounded single-/two-node load profiles pass. Exact performance numbers
are now published, but their low HTTPS throughput explicitly prevents an
enterprise-capacity claim.

## Verification

- PackWrite: valid, zero warnings.
- Spec: strict valid, zero warnings.
- Kujo checks: pass.
- Deterministic core: 17 assertions pass.
- SMTP wire contracts: 21 assertions pass.
- Inbound SMTP state/security: 28 state/boundary assertions and 9 open-relay negative scenarios pass.
- Inbound SMTP interoperability: 23 independent-client checks cover TCP/STARTTLS, MAIL SIZE/BODY, actual relay/cross-tenant denial, local acceptance, peer metadata, private raw evidence and body-free inspection.
- IMF/MIME parser: 47 IMF and 53 MIME assertions in both runtimes, 17 independent IMF Python checks, 38 VM/interpreter/schema transfer-inspection checks, 13 large file-range checks and 18 TCP/TLS policy/persistence checks pass.
- MIME interoperability: 25 checks validate the canonical schema and match Python's standard-library parser for media type, part and attachment counts plus RFC 2231 continued filenames; unsafe filename policy is independently contrasted.
- Feedback normalization: 54 DSN/ARF/RFC 9991 parser, full-MIME and origin-authentication assertions pass in VM and interpreter modes; 23 retained-inbound integration checks cover canonical ingestion, replay, tenant isolation and fail-closed source/authentication policy.
- SMTP interoperability/security: 78 loopback checks pass, including verified TLS 1.3, post-upgrade EHLO, signed-wire DKIM, independently observed one-click headers, downgrade refusal, durable direct delivery and safe authenticated-relay fallback.
- DKIM: 16 Kujo assertions, 3 independent cryptographic checks and lifecycle integration checks pass, including the RFC relaxed empty-body vector, OpenSSL verification and mode-0600 key rotation ordering.
- Reputation Guard/warmup/IP pools: 33 deterministic plus 29 observed-ledger integration checks cover signal consistency and orphan-feedback fail-closed behavior, thresholds, multi-reason metrics, evidence-capped windows, idempotent and late-signal-aware snapshot apply, scoped ceilings/quarantine isolation, manual quarantine, conservative recovery, observed-health warmup, address validation, pool isolation and scheduler guard denials.
- Integration: 108 checks pass, including normalized DSN/ARF transactional ingestion/replay/privacy/binding/suppression, reputation/warmup and conflict-safe IP-pool plan/apply/selection evidence, scheduler quarantine enforcement, credential plan/apply/private-file/revocation, idempotency, atomic lease ownership, bounded retry deferral, delivery-result persistence and lease-expiry recovery.
- One-click unsubscribe: 24 unit checks and the API/SMTP integration paths cover HTTPS/origin gating, token privacy/binding, exact POST validation, automatic headers, immediate suppression, replay and trace evidence.
- HTTP API integration: 102 checks pass, including authentication, scopes, tenant-bound trace, idempotent submission, automatic one-click unsubscribe, unknown-field/content-type rejection, secret revocation, buffered-body rejection, preflight upload denial, more-than-8-MiB streaming upload, strict artifact-path validation, exact hash/size, non-mutating cross-tenant denial, payload-bound replay/conflict, upload-response schema validation, one-submission consumption and content-free receipts.
- SDKs: 73 Kujo/Python/TypeScript contract checks pass, including upload reference typing, streaming file/blob transports, exact headers, bounds, schema enforcement and real Kujo VM upload/submission/trace calls.
- HTTP upload interruption recovery: 18 checks kill the serving process with a partially written private spool and prove mode/size bounds, body-free exact-plan selection, explicit collection and schema-valid durable receipt.
- Authenticated feedback API: 57 checks pass across dedicated scope denial, canonical base64/format bounds, tenant-override rejection, DSN/ARF/TLS-RPT/gzip-DMARC persistence and replay, cross-tenant denial, complaint privacy, fail-closed evidence-permission verification and secret-free responses.
- Bounded concurrent SMTP services: 27 independent checks pass for simultaneous STARTTLS inbound persistence, simultaneous authenticated submission queueing, socket-derived per-IP admission, deterministic 421 denial and lease cleanup.
- Eval: all 92 expanded foundation gates pass in 1,800,779 ms, including the canonical `kujo doctor email` profile/schema contract, bounded concurrent HTTPS and its security/recovery suite, the bounded attachment-upload and interruption-recovery contract, exact RFC 9990 aggregate and RFC 9991 failure-report normalization/persistence, RFC 9989 DMARC VM/interpreter and end-to-end enforcement, receive-time SMTP DATA streaming, deterministic crash-spool recovery, bounded concurrent SMTP, bounded MIME transfer inspection, signed external open-relay readiness, authenticated tenant-bound feedback ingestion, bounded compressed DMARC extraction, independent DKIM verification, destination-aware observed reputation signals, Reputation Guard/warmup/IP-pool source verification, DSN/ARF normalization, SPF, one-click unsubscribe, inbound SMTP and durable direct/relay execution.
- Fence: 0 violations.
- Muzzle: the reproducible SDK packaging workflow succeeded in 50,835 ms with byte-identical Python/npm artifacts, isolated installs, client regressions, schemas and strict Spec evidence; its focused Eval gate passed among 116 current checks. The streaming MIME body charset workflow succeeded in 70,272 ms and the RFC 2047/RFC 2231 charset workflow in 70,827 ms. The prior full verification workflow succeeded in 3,547,265 ms with `make verify`, all 92 then-current Eval gates, PackWrite validation and strict Spec validation; the focused bounded-upload workflow succeeded in 161,205 ms, and the release webhook integration also passed 25 consecutive isolated runs. Runnable MCP evidence is `tests/mcp_server_integration.sh` with 34 scoped runtime, idempotency, malformed-input, cross-site/DNS-rebinding denial, scope-denial, tenant-isolation and secret-redaction checks.
- Sustained hardening: 12/12 focused Eval gates pass. Successful component
  Muzzle runs cover 64-message/four-client HTTPS and SMTP, 32-message/two-node
  PostgreSQL scheduling, five protocol-corpus repetitions per runtime and two
  120-second native decompression targets. The aggregate content-free receipt
  is `evidence/sustained-hardening/receipt.json`.
- Linux supervision: `systemd-live-certification` passes in 253.070 seconds;
  `evidence/systemd-live/receipt.json` records all five units, the 130-second
  soak, forced restart and VM reboot recovery without secrets or message data.
- Workcell: no-network hostile SMTP/MIME run `wc-21f3915ee14545d28b06f94c5d57e127` passed 6 policy checks, 9 open-relay negatives and 19 MIME adversarial checks; its five-file manifest verified offline.
- Loop Engineering: product gates passed, but the harness reached `blocked` after its generated evidence contained trailing whitespace and the diff gate failed three times; those evidence files were normalized afterward. The earlier recorded SSH blocker is resolved and the repository is pushed.

## 2026-09-04 Yahoo and Microsoft provider feedback slice

Yahoo CFL and Microsoft JMRP now use stored tenant/sending-domain reporter
policies before canonical ARF processing. Yahoo requires its published exact
`feedback@arf.mail.yahoo.com` envelope identity and passing
`d=arf.mail.yahoo.com`; Microsoft requires explicit operator pins from the
enrolled route because its public documentation does not publish stable report
origins. Both bind the actual inbound SMTP recipient, From domain, passing DKIM,
ARF Reported-Domain, original message and recipient before complaint,
suppression or reputation mutation. Spoofed and cross-tenant fixtures fail
closed.

Microsoft SNDS operator-normalized per-IP observations are bounded, validated,
privately retained and connected to Microsoft-only queue gating. BAD input
quarantines Microsoft delivery and LOW input tightens it without relaxing local
policy. The current portal-generated access URL is stored only in a mode-0600
file and restricted to the exact HTTPS portal origin with DNS pinning, private
destination denial, no redirects and a 2 MiB response cap. Microsoft's public
portal does not expose the enrolled response schema, so unknown live formats
return `MICROSOFT_SNDS_RESPONSE_FORMAT_UNSUPPORTED`. This is deliberate and
means live enrollment/interoperability remains incomplete.

Evidence: 31 provider unit/schema checks, 40 provider integration/Guard checks,
29 reporter-origin/complaint/suppression checks, ordered migration 37, and
`docs/PROVIDER_FEEDBACK_2026-09-04.md`.

## PostgreSQL shared-content lifecycle update

PostgreSQL schema v5 now owns the canonical manifest/body/attachment reference
ledger for cluster submissions. A single advisory guard spans actual CAS
publication, acceptance, collection, backup and restore, preventing deletion
from racing new admission. Bounded collection releases only terminal,
retention-expired references and uses exact plan hashes. Zero-reference objects
cross a durable `COLLECTION_PENDING` receipt boundary before unlink, so a
forced interruption is reconciled rather than guessed. Backup copies one
locked, verified active inventory into a second private CAS; restore validates
the canonical manifest and independently resolves every active database object.
The isolated PostgreSQL lifecycle fixture and the real two-node HTTP path prove
reference cardinality, shared-object retention, VM/interpreter plan parity,
wrong-plan refusal, interruption recovery, simulated-loss restore and absence
of paths/content in machine receipts. The later S3-compatible slice extends the
same lifecycle contract to remote storage, including orphan discovery,
S3-to-filesystem backup, injected remote loss and filesystem-to-S3 restore.
Full PostgreSQL schema-v8 database backup/restore is implemented with encrypted
custom archives, external-service identity binding, deterministic plan/apply,
exact verification and real process-kill reconciliation. Live production
restore drills, external-store certification and sustained load remain
incomplete.

## PostgreSQL database disaster-recovery update

`src/cluster_database_dr.kujo` adds deterministic plan/apply backup, restore and
restore-reconciliation commands for the complete PostgreSQL schema-v8 metadata
plane. It requires quiescence, verifies the exact migration history and all 38
tables, binds a mode-0600 libpq service file to Kujo's connection identity, and
uses an exported snapshot plus table/advisory locks for a consistent dump.
Custom archives are streamed through authenticated encryption before atomic
publication; plaintext staging is mode 0600 and removed. Restore accepts only
an empty target, authenticates and inventories the archive, executes one
PostgreSQL transaction and verifies exact row-count identity.

The independent integration kills the Kujo process after a completed dump and
again after `pg_restore` commits. Backup safely replaces scoped staging; restore
fails closed with a deterministic reconciliation plan instead of guessing or
replaying. Wrong plans, keys, archive bytes, service permissions, service/database
identity and non-quiescent state all fail before unsafe mutation. Machine output
conforms to versioned schemas and contains no database URL, service path, key or
message body. Production backup scheduling, off-host retention and live RPO/RTO
drills remain deployment evidence rather than implementation claims.

## Known limitations and deferred items

Hardened systemd units supervise HTTPS, inbound SMTP, authenticated submission,
the outbound scheduler and the webhook dispatcher as an unprivileged service account.
They grant listener processes only `CAP_NET_BIND_SERVICE`, isolate writable
state, set explicit production gates, restart unexpected exits, and use a
bounded helper that applies the canonical drain contract and waits for the main
PID before systemd termination. A versioned, secret-free deployment manifest
and 60 focused checks cover these contracts. A local Ubuntu 24.04 systemd VM
now passes `systemd-analyze verify`, all five activations, a 130-second soak,
forced-service restart and VM stop/start recovery. Public production-host
activation, real certificates, DNS/PTR, ClamAV unit ordering and Internet
traffic remain incomplete and are not represented as passing.

All production-critical limitations are listed in `docs/PRODUCTION_READINESS.md` and mapped in `docs/TRACEABILITY.md`. Reusable Kujo TLS/STARTTLS/certificate, DNS including stable negative-response identity, TCP peer/timeout/source-binding/endpoint metadata, IP classification/bind probing, bounded compression, bounded private spooling, preflight-authorized HTTP upload routing, strict streaming file HTTP policy, atomic no-replace file adoption, bounded transfer decoding/inspection and bounded namespace-aware XML primitives plus the first durable queue, supervised single-node scheduling and webhook dispatch, direct/relay execution, signed external open-relay readiness, DKIM signing/lifecycle, scoped API/SDK/MCP clients, complete outbound submission shapes, recursive SPF, RFC 9989 DMARC enforcement, RFC 9990 aggregate normalization, RFC 9991 failure-report normalization, scoped feedback ingestion, one-click, managed webhook/unsubscribe signing-key rotation, retained outbound and inbound/provider artifact collection, bounded concurrent inbound/submission services, bounded native HTTPS, process-kill/ambiguous-outbound recovery, PostgreSQL-coordinated shared-CAS lifecycle, PostgreSQL-authoritative dynamic reputation/warmup scheduling, PostgreSQL-authoritative service control/health/admission, PostgreSQL-authoritative feedback mutation, an S3-compatible object-storage adapter and a fail-closed Kujo-native ClamAV INSTREAM adapter are resolved. The most important remaining blockers are live external object-storage certification and policy evidence, full PostgreSQL disaster recovery, real current-signature ClamAV deployment evidence, live Linux/public deployment, a live public-listener relay receipt, DKIM live lifecycle proof, live SPF authorization proof, public provider-origin adapters, provider enrollments and sustained fuzz/load/live evidence.

That historical blocker list is superseded for PostgreSQL disaster-recovery
implementation, current-signature ClamAV interoperability, bounded sustained
load/fuzz and local Linux systemd activation. Remaining blockers are selected-
vendor object-storage and database recovery drills, production-host scanner
refresh/soak, public SMTP/HTTPS/DNS/PTR/authentication evidence, a fresh signed
public open-relay receipt, real direct/relay/inbound/webhook flows and enrolled
provider feedback.

The full-PostgreSQL-disaster-recovery blocker in the preceding baseline is
superseded at the implementation/offline-contract level. Schema-v8 metadata is
backed up through an exported snapshot and exact inventory, encrypted before
atomic publication, restored only into an empty target and reconciled explicitly
after a real post-commit process kill. Live production drills, off-host
retention and measured RPO/RTO remain release-environment evidence gates.

The real-current-signature ClamAV blocker in the preceding baseline is also
superseded at the implementation/evidence level by
`evidence/clamav-live/certification.json`. The remaining scanner work is Linux
deployment-host activation, refresh recovery and soak, not adapter
interoperability.

The object-storage limitation in the preceding baseline is superseded at the
implementation and offline-contract level. `src/s3_store.kujo` provides
Kujo-native AWS SigV4, streaming PUT/GET, private tenant-hashed exact-hash
caching, DELETE, strict HTTPS/SSRF policy, remote readiness and deterministic
paginated inventory. Kujo core commit `0d692c1` supplies strict per-file
HTTP timeout, destination policy, DNS pinning, redirect refusal and mode-0600
atomic downloads. Independent 1,001-object pagination and PostgreSQL
lifecycle/disaster-recovery fixtures pass. Live vendor certification and
provider-side encryption/versioning evidence remain explicit gates.

The SDK-packaging limitation in the preceding baseline is superseded. The
repository now builds deterministic Python wheel/source and npm artifacts in
isolated staging, emits a versioned content-free digest receipt and proves two
builds byte-identical before installing both client packages in isolated
consumers. Publishing those artifacts to public registries is intentionally
outside the repository build and remains an operator release action.

## Evidence index

- Sustained hardening: `evidence/sustained-hardening/`,
  `schemas/sustained-hardening.schema.json`, Muzzle run
  `performance-load-1788653867162-6d448776490a4a40932a303f9d3d0371`,
  component runs indexed in `evidence/INDEX.md`, and
  `eval_results/sustained-hardening/`. The 64-message/four-client network
  profile, 32-message/two-node scheduler race, repeated dual-runtime protocol
  corpus and 120-second native targets pass. The measured throughput and
  latency remain below production targets.
- Local Linux systemd: `evidence/systemd-live/`,
  `schemas/systemd-live-certification.schema.json`, and Muzzle run
  `systemd-live-certification-1788655247505-b09b37d992454239bf14b8d9ab60ff05`.
  Five units pass activation, soak, forced restart and VM reboot recovery; no
  public-network claim is made.
- PostgreSQL coordination: `src/cluster.kujo`,
  `tests/postgres_cluster.sh`, `tests/postgres_cluster_tls.sh`,
  `schemas/cluster.schema.json`, and Kujo commits
  `67c0cbe`/`06f0900`/`985454b`. The gate uses real isolated plaintext-fixture
  and verified-TLS PostgreSQL databases, two
  concurrent migrators and eight independent Kujo lease workers; it also tests
  rolling config compatibility, drain, event atomicity, safe/ambiguous recovery
  and credential-file redaction. The TLS gate additionally proves both runtimes,
  forced TLS 1.2+, supplied-CA-only peer/hostname verification, unsafe trust
  material denial and secret-free mismatch/plaintext failures. Shared body
  storage is implemented and adopted by submission; canonical two-node
  HTTP/SMTP acceptance, scheduler/delivery and immutable
  control authority are integrated. `tests/postgres_cluster_control.sh` and
  `schemas/cluster-control-snapshot.schema.json` prove exact local drift
  detection, revocation, DKIM identity and secret-free status. Shared dynamic
  reputation/warmup policy is covered by schema-v6 evidence and service state by
  schema-v7 evidence and feedback authority by schema-v8 evidence. CAS lifecycle is
  covered by the schema-v5 evidence below.

### Canonical PostgreSQL control authority update

This update supersedes earlier statements in this report that credentials,
policies, keys or the whole control plane remain SQLite-authoritative.
Immutable PostgreSQL snapshots now authorize domains, scoped bcrypt
credentials, send-limit policies, DKIM public identities, relay credential
fingerprints and IP-pool definitions. Production API, SMTP and scheduler paths
require an exact active snapshot and block local drift. Node-local DKIM private
keys must pass owner-only file checks and a cryptographic challenge against the
canonical public identity. Dynamic reputation/warmup scheduling is now
PostgreSQL-authoritative. Shared service control is schema-v7 authoritative and
feedback mutation is schema-v8 authoritative. A bounded 32-message two-node
campaign passes, but production-scale multi-node capacity and live external
object storage remain incomplete, so HA remains unclaimed.

See `evidence/INDEX.md`, `.loop-engineering/`, `.eval-results/` (local generated), Muzzle reports (local generated), Workcell receipts (local generated), and RunLedger run `2026-08-31-codex-kujo-email-v1-foundation-001`.
## 2026-09-04 DNS plan/apply slice

The control plane now emits deterministic provider-neutral DNS desired-state
diffs and can translate reviewed changes to Cloudflare's official HTTPS API.
Plans use stable action/reason contracts, include the selected DKIM public key,
separate PTR, block unmanaged conflicts and proxied mail hosts, and never delete
unknown records. Apply requires an exact plan hash, explicit live gate,
mode-0600 exact-zone token and separate destructive approval. Migration 34
adds durable content-free receipts written before mutation; partial or
ambiguous attempts block blind replay. Twenty-two unit and 38 integration/crash
checks pass. Live Cloudflare mutation/propagation and Route 53 remain
explicitly incomplete.
