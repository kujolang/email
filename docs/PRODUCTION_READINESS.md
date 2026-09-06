# Production readiness assessment

Verdict: **NOT READY FOR PRODUCTION OR INTERNET EXPOSURE**.

Last assessed: **2026-09-06**, including Email behavior through `812dbd3`
and Kujo `c3522a8` / `114a5a9`. This is the current readiness summary. The dated implementation
history below records earlier bounded evidence; it does not override the open
items here. Canonical read-only diagnostics remain `kujo doctor email`.

## Current verification status

The follow-up fixes the imported VM callback defect and additional DNS, SMTP,
Unicode storage and DKIM correctness issues. Isolated Workcell verification now
passes. Final repository verification is being refreshed; production remains
blocked. See the [follow-up ledger](../evidence/runtime-followup/README.md).

| Evidence | Latest result | Limit |
| --- | --- | --- |
| Runtime callback/native-byte contracts | 8/8 passed on Linux and macOS, both engines per test | Source containing `c3522a8` required; published 1.3.1 predates the fix |
| Runtime regressions | 842 library passes, 7 ignored; 86 native boundary passes; 123 other security/parity/inventory passes | Bounded suite selection; rebased Linux library run also passes |
| Product Eval | Prior 136/136 pass; current 137-test campaign pending | Prior results do not verify the new code |
| Focused hardening Eval | 2/2 passed | Covers the selected regressions |
| Configured Loop gates | Prior 12/12; refresh pending | Historical gates are not a current-code pass |
| Repository tests | Fresh uninterrupted run pending | Initial follow-up run failed when the host could not fork; bounded-worker rerun retained separately |
| Protocol/parser soak | Prior 20,500 matching assertions; fresh repeat pending | Initial fresh run hit host process pressure |
| Native decompression fuzz | Fresh 120 seconds per target requested; pending | Prior campaigns remain dated evidence |
| Isolated Workcell workload | Pass at Email `c76e2b3`, corrected Linux runtime; integrity pass and cleanup complete | Run `wc-5d44ed2546d245fea1a29b4f45abc904`; network none, isolated clone, untrusted fixtures |
| Security/correctness review | Manual boundary review and reproduced fixes recorded | [Scope and limits](../evidence/runtime-followup/review.md); deep-security-scan skipped; no exhaustive absence claim |

Results, raw-run references and scope limits are in the
[hardening ledger](../evidence/precert-hardening/README.md),
[machine receipt](../evidence/precert-hardening/receipt.json) and
[product Eval summary](../evidence/precert-hardening/product-eval-summary.json).
The newer [follow-up evidence](../evidence/runtime-followup/README.md)
supersedes historical callback and stopped-VM blockers. No public certification
gate was completed in either slice.

## Work remaining before a complete pre-certification claim

1. **Finish final verification.** Retain a fresh uninterrupted `make verify`,
   follow-up Eval, Spec, PackWrite, Loop and fuzz receipt after the latest fixes.
   The earlier split run and the process-pressure failure are not clean passes.
2. **Recheck provider requirements at certification.** Manual protocol review
   and independent DKIM/SMTP oracles are recorded. Fresh Yahoo/Microsoft source
   retrieval was incomplete; no comprehensive current provider revalidation is
   claimed. Deep-security-scan remains skipped at the user's direction.
3. **Continue profiling and optimization before capacity claims.** The measured
   HTTPS throughput and latency do not demonstrate medium/high-volume capacity.
   Preserve durability, tenant isolation and ambiguous-send protection while
   investigating startup, authentication and database contention. The native
   byte-count primitive removes one measured hot path; it does not prove a
   production throughput or latency target.

The actionable checklist is [agent/TODO.md](../agent/TODO.md). A clean working
tree and passing configured gates do not close these items.

## Performance and agent-output limits

The retained 2026-09-05 sustained profile used 64 messages at concurrency four:
HTTPS achieved **0.130 accepted messages/s with 68.6-second p95**. It remains the
sustained local baseline, not a production-capacity result.

The 2026-09-06 paired eight-message/concurrency-four measurements were on a
different local environment with other verification active:

| Metric | Before | After |
| --- | ---: | ---: |
| HTTPS accepted messages/s | 0.362 | 0.393 |
| HTTPS p95 milliseconds | 14,016.225 | 18,006.349 |
| SMTP messages/s | 1.183 | 1.501 |
| Queue transition pairs/s | 0.349 | 0.379 |

HTTPS p95 worsened. These small runs do not establish a throughput improvement
or supersede the sustained baseline. The separate stalled-body regression
does demonstrate that a slow request body no longer holds the mutation lease.
See the paired receipts in the hardening ledger.

The follow-up's paired byte-count benchmark uses identical input and runtime:
64 calls over 917,504 UTF-8 bytes fall from a median **1,633.118 ms to
143.408 ms** (about **11.4×**, 91.2% reduction). Background compilation was
active. [Three paired measurements](../evidence/runtime-followup/byte-length-pairs.json)
establish a narrow counting improvement, not end-to-end capacity.

Opt-in `--compact` preserves exact JSON and repeatability. Current sampled queue
output is 301 → 245 bytes; DNS is 2,987 → 2,081 bytes. DNS includes new approval
target metadata, adding 49 compact bytes over the earlier plan. Regression
ceilings are 512 and 4,096 compact bytes for these fixtures. These are **byte
measurements**, not tokenizer counts or a global agent-output bound.

## External certification: all ten gates remain open

| Gate | Required evidence |
| --- | --- |
| 1. Selected S3-compatible service | Real vendor/bucket certification, including operational storage policy |
| 2. Production PostgreSQL | Selected-service backup/restore and disaster-recovery drill |
| 3. Public Linux host and TLS | Stable public IP, production certificates and deployed service evidence |
| 4. DNS and PTR/rDNS | Authorized public record application, propagation and provider-controlled reverse DNS |
| 5. External open-relay probe | Fresh independently signed receipt bound to the real public listener |
| 6. Mail authentication and transport | Live SPF, DKIM, DMARC, MTA-STS and TLS-RPT proof |
| 7. Outbound delivery | Controlled direct-to-MX delivery and configured relay fallback |
| 8. Public inbound flows | SMTP, one-click unsubscribe and signed webhook evidence |
| 9. Provider feedback | Real Google, Yahoo and Microsoft enrollment and ingestion |
| 10. Production capacity and soak | Defined medium/high-volume thresholds and production-host soak/failure evidence |

Use the [production-certification handoff](../agent/PRODUCTION_CERTIFICATION_HANDOFF.md)
for operator inputs, execution order, safety stops and acceptance criteria.
Local implementation, loopback interoperability, historical systemd evidence
and fixture escape hatches cannot substitute for these receipts. No public
deployment, DNS mutation, Internet send or production credential use is
authorized merely by this readiness assessment.

## Dated implementation and evidence history

The following records describe what individual slices established at the time.
Read claims such as “closes” or “complete” within their stated local contract;
current blockers and limits above remain authoritative.

The 2026-09-05 sustained-hardening slice removes the default 120-second Kujo
scheduler deadline only for the five explicitly recognized, externally
supervised Email services. Ordinary programs retain the fail-closed deadline.
A 64-message/four-client HTTPS and SMTP profile completes with zero request
errors; two PostgreSQL scheduler nodes deliver 32 messages exactly once with
zero duplicate attempts; five VM plus five interpreter parser campaigns agree
across 20,500 assertions; and two native decompression targets run for 120
seconds each without crash, timeout or OOM artifacts. The combined Eval passes
12/12. This clears the bounded local sustained-development gate, not the
production-capacity gate: HTTPS achieved only 0.130 accepted messages/s with
68.6-second p95 latency.

All five hardened service units also activate under an x86-64 Ubuntu 24.04
systemd VM as the unprivileged `kujo-email` user, from the installed read-only
source directory, with loopback listeners. They remain active for a 130-second
soak, recover automatically after a forced webhook-service `SIGKILL`, and
recover after the VM is stopped and started. This clears local Linux
activation/restart/reboot evidence. It does not prove a public listener,
production certificates, public DNS/PTR, ClamAV service ordering, Internet
delivery or a host-reboot campaign on the selected production provider.

The 2026-09-05 feedback-authority slice adds PostgreSQL schema v8. DSN hard
bounces, ARF complaints and one-click unsubscribe atomically persist normalized
facts, suppression state, queue/recipient transitions, immutable events and
Reputation Guard signals. DMARC aggregate/failure reports, TLS-RPT and provider
observations bind to the immutable tenant/domain control snapshot. Raw bounded
reports use shared-CAS references that participate in deterministic retention,
content backup and restore. A two-node fixture proves concurrent replay,
cross-node suppression before queueing, tenant denial and local SQLite poisoning
resistance. This closes shared feedback mutation. The subsequent S3-compatible
slice closes the production object-storage implementation contract, but not
live external-service certification, database disaster recovery or sustained
capacity.

The 2026-09-05 S3-compatible slice adds Kujo-native AWS SigV4, streaming
PUT/GET, private tenant-hashed caching, deletion, remote readiness and bounded
paginated inventory. PostgreSQL lifecycle evidence covers pre-admission
orphans, registered objects, feedback artifacts, S3-to-filesystem backup,
injected remote loss and filesystem-to-S3 restore. Production configuration
requires public HTTPS, private-destination denial, DNS pinning and redirect
refusal. The independent fixture is protocol and failure evidence, not
certification of a selected vendor's encryption, durability or versioning
policy.

The 2026-09-05 service-authority slice adds PostgreSQL schema v7. Monotonic,
plan-hash-bound service controls survive registration without overwriting
`PAUSED` or `DRAINING`; shared worker heartbeats expose freshness across nodes;
and one advisory lock serializes per-peer concurrency and rate admission for
SMTP and HTTPS. Scheduler, webhook, SMTP and HTTPS cluster paths fail closed on
authority/configuration loss while non-cluster deployments retain SQLite.
Focused two-node races, expired-lease recovery, SQLite-poison resistance,
VM/interpreter projection parity and real supervised scheduler runs pass.
Kujo core commit `fe68318` makes synchronous PostgreSQL connect, query, execute,
transaction and destruction safe inside `parallel_map` workers. This closes
shared service control, not sustained capacity or database disaster recovery.

The pre-2026-09-05 eight-message performance baseline was superseded by the
2026-09-05 sustained result. That sustained report is
`evidence/sustained-hardening/single-node.json`; raw output remains in Muzzle
run `performance-load-1788653867162-6d448776490a4a40932a303f9d3d0371`.
Worker/authentication/runtime startup, SQLite mutation serialization and host
process pressure still require profiling and optimization before medium or
high-volume readiness.

The 2026-09-05 PostgreSQL dynamic-policy slice adds schema v6 and closes the
previously local Reputation Guard/warmup scheduler boundary. Independent nodes
reserve rate and concurrency capacity under one tenant/domain advisory lock;
only a reserved canonical lease may start network execution. Delivery and
normalized feedback signals are immutable and idempotent, fresh bounded Google
Postmaster or Microsoft SNDS observations can tighten destination policy, and
node-local SQLite poisoning cannot alter the decision. The focused fixture,
canonical scheduler and eight-message two-node authenticated-relay race pass.
Schema v8 subsequently makes DSN/ARF/unsubscribe and report mutation
cluster-canonical. A bounded 32-message/two-node scheduler campaign now passes,
while production-scale load remains unproven. Shared service-control state is
closed by schema v7.

The 2026-09-05 PostgreSQL slice closes the generic typed-parameter and nested
runtime gaps and establishes a tested multi-process coordination contract.
Two independent migrators serialize through a transaction advisory lock; eight
independent Kujo workers uniquely claim eight rows with `FOR UPDATE SKIP
LOCKED`; exact configuration digests gate heartbeats and claims; draining
blocks new work; and recovery distinguishes safe pre-network deferral from
ambiguous post-network quarantine. Transition events commit with their state
changes, database credentials remain in a mode-0600 file, and failed migration
DDL rolls back without a version stamp. This did not by itself close multi-node
product readiness. The subsequent cluster-HTTP slice now makes PostgreSQL and
the shared CAS canonical for HTTP acceptance, payload-bound idempotency,
quota/suppression gates, queue/event projection and trace across two independent
nodes. Authenticated SMTP submission uses the same shared acceptance path, and
independent outbound scheduler nodes now lease, materialize, execute and commit
delivery results through PostgreSQL and the shared CAS. Immutable PostgreSQL
control snapshots now authorize domains, scoped bcrypt credentials, send-limit
policies, DKIM public identities, relay credential fingerprints and IP pools;
production nodes block missing/retired identity and exact local drift. Schema
v5 records canonical content references, serializes admission against
collection, reconciles interrupted deletion and verifies content backup/
restore. PostgreSQL schema v6 now owns destination/message-kind reputation
snapshots, warmup ceilings, provider observations, immutable feedback/delivery
signals and atomic pre-network guard reservations. Schema v7 owns service
control, health and admission, while schema v8 owns cluster feedback mutation.
Both shared-filesystem and S3-compatible content backends are implemented. A
bounded 32-message/two-node scheduler campaign exists, but no production-scale
multi-node campaign or live external S3 certification exists.

The 2026-09-05 PostgreSQL TLS slice adds a reusable Kujo database primitive and
makes it the default cluster connection path. Independent TLS-enabled
PostgreSQL fixtures prove VM/interpreter success, forced TLS despite an input
`sslmode=disable`, TLS 1.2 minimum configuration, peer trust and hostname
verification, plus rejection of hostname mismatch, an untrusted CA, a
plaintext server, missing/unsafe CA files and secret reflection. An ordinary
plaintext connector remains only for an explicit double-gated loopback test
fixture. This closes transport authentication for the implemented coordination
path; it does not close service-metadata adoption, database-role design or the
multi-node load gate.

The 2026-09-05 shared-blob slice adds a bounded tenant-partitioned
shared-filesystem content-addressed store. Atomic no-replace publication,
eight-process mixed VM/interpreter collision handling, exact mode/size/hash
verification, tamper rejection, cross-tenant denial, deterministic plan/apply,
path/content-redacted schemas, submission deduplication and independent-node
MIME materialization pass focused evidence. Migration 39 records the backend
and opaque reference while preserving legacy private blobs. PostgreSQL schema
v5 closes global reference accounting for the cluster profile with plan/apply
collection, durable interrupted-delete reconciliation and verified content
backup/restore. The filesystem CAS is still not an S3-compatible production
object-storage adapter.

The 2026-09-04 abuse-limit slice closes the previously listed local
per-key/tenant/destination counter gap. Versioned conservative 5-minute and
hourly policies now cover every tenant, sending domain and API/SMTP credential;
wildcard destination policies maintain independent domain buckets. An exact
SQLite immediate transaction serializes concurrent check-and-reserve before
queue insertion, exact idempotent replay is not charged, and HTTP 429/SMTP 452
denials retain stable body-free evidence. Plan-hash-bound operator mutation,
schema migration 38 and 46 integration assertions pass. Kujo core supplies the
new generic capability-gated `db_begin_immediate` primitive at commit
`a3be841`, with Rust and
VM/interpreter evidence. Sustained multi-node abuse-control load and broader
behavioral anomaly models remain incomplete.

The 2026-09-04 RFC 2231 slice closes legacy charset conversion for RFC 2047
encoded words and MIME parameters. Kujo core commit `9c59c84` provides strict,
bounded, no-replacement decoding after the committed capability probe proved
the generic gap. Continued parameters, charset/language metadata, malformed
percent encodings, duplicate/gapped/ambiguous forms and post-decode filename
safety pass dual-runtime and independent Python/schema evidence. The follow-up
Kujo core commit `52aac34` adds strict fixed-memory transfer-plus-charset
conversion for file ranges. Email now accepts valid registered legacy text
charsets, records separate raw and normalized UTF-8 identities without body
content, and rejects malformed input, NUL and output expansion beyond policy.

The 2026-09-04 authenticated-feedback MIME slice closes local RFC 3464, RFC
5965 and RFC 9991 container extraction for reports already accepted by Kujo
inbound SMTP. It validates a 4 MiB-capped `multipart/report`, exact part
ordering and machine encoding, tenant-owned mode-0600 size/hash evidence, a
null DSN return path, and persisted aligned DMARC/DKIM/SPF authentication
before the canonical transaction. Fixture evidence covers bounce, complaint
and failure-report persistence plus fail-closed unsafe and unauthenticated
sources. Public reporter-specific trust adapters and live provider evidence
remain release blockers.

The 2026-09-04 RFC 8314 slice adds submission-only implicit TLS to both serial
and bounded concurrent service profiles. The TLS handshake happens before the
SMTP greeting, port 465 is the default when no port is supplied, scoped AUTH is
still mandatory, inbound profiles reject the mode, and malformed handshakes
are contained without killing the listener or leaking plaintext SMTP. Local
independent interoperability is proven; live public-listener evidence remains
a release blocker.

The 2026-09-04 SMTPUTF8 boundary slice makes the optional extension explicitly
unsupported rather than accidentally permissive: EHLO never advertises it,
MAIL/RCPT return RFC 6531 `X.6.7` failures for internationalized paths, and
API/SDK normalization plus outbound serialization reject those envelope
addresses before persistence or network work. Full internationalized-address
support remains an optional deferred feature and is not a production claim.

The 2026-09-04 SPF slice completes deterministic RFC 7208 macro expansion,
forward-confirmed `%{p}`, required-but-discouraged PTR evaluation, publisher
`exp` handling and real SMTP session context with bounded fixture evidence.
Any older wording below that lists “SPF macro expansion” as incomplete is
superseded. Live public SPF authorization evidence remains a release blocker.

The 2026-09-04 managed signing-key slice completes webhook and unsubscribe
creation, activation, bounded grace overlap, dual-signing, queued-link key
binding and audited retirement with mode-0600/fingerprint enforcement. Any
older wording below that lists managed webhook or unsubscribe key rotation as
incomplete is superseded. Live public deployment evidence remains a blocker.

Implemented and verified at foundation level: PackWrite package, bounded Loop workflow, Kujo-native deterministic core policies, versioned inbound/submission SMTP state and open-relay model, serial fixture listeners plus explicitly enabled bounded concurrent STARTTLS inbound/authenticated-submission services, and a signed external open-relay challenge/receipt workflow. Concurrent services cap Kujo workers, isolate SQLite/WAL connections, use socket-derived peer IPs, enforce per-IP active/rate limits through expiring leases and retain private evidence/body-free inspection. SMTP DATA is received line-by-line into a retained, bounded mode-0600 private spool, atomically published with size/SHA-256/durability facts, and stale unreferenced crash artifacts use read-only plan plus explicit quarantine apply/receipt semantics. The external Kujo probe performs nine fresh-session unauthenticated relay attempts, never issues `DATA`, signs canonical observations with a pinned RSA key, and only a fresh, public-source, exact-domain/host/port-bound receipt can promote Doctor or live delivery readiness. Bounded MIME metadata parsing, retry jitter, provider grouping, explicit multi-signal Reputation Guard/rate/concurrency decisions, conservative warmup, persistent explainable snapshots, tenant-scoped deterministic IP-pool plan/apply/inspection/assignment state with source-bound fixture SMTP, verified-STARTTLS authenticated relay transport, owner-only credential references and tenant-bound relay configuration, and immutable direct/relay route plans with normalized implicit/null MX semantics and ambiguous-acceptance quarantine decisions are present. DNS plan and live verification, TLS host readiness, Doctor readiness states, SQLite/WAL schema, idempotent local and HTTP acceptance, tenant-bound scoped credential lifecycle, pre-queue suppression, atomic queue leases, deterministic retry result application, expired-lease recovery, immutable delivery-attempt evidence, immutable events, body-free tenant-scoped trace, schemas/OpenAPI/MCP manifest, primary-source matrices, Fence boundaries, Muzzle-preserved verification and a no-network Workcell policy-fixture run are also present. Reusable DNS, verified TLS/STARTTLS, bounded HTTP/compression/private spooling, socket-derived TCP endpoints/timeouts and source-bound TCP are present in Kujo core at commits `5d9fdc2`, `32df023`, `7e3cd9d`, `bd1fdd0`, `eaff4f3`, `64b3342`, `768e09d`, `d8882b2`, `ea4f173` and `6f5b487` with capability, boundary and round-trip tests.

The loopback API now supports a separate-scope 1..20 MiB raw attachment
upload. Metadata authorization precedes body intake; fixed-memory private
spooling, atomic no-replace publication, payload-bound idempotency,
tenant/single-submission consumption, Kujo/Python/TypeScript SDK parity and
process-kill residue collection are verified. The separately enabled native
HTTPS profile now adds bounded concurrent workers, strict HTTP/1.1 framing, TLS
1.2+, per-IP active/rate admission, certificate reload, drain/resume and
process-kill lease recovery. Its local evidence does not replace live public
deployment and policy-fetch proof.

SQLite schema migration is now ordered through version 39. Exact version/name
history validation, one `BEGIN IMMEDIATE` upgrade transaction, post-lock
revalidation, interruption rollback, exact restart, concurrent starter
serialization, deterministic status output and VM/interpreter legacy-reader
parity pass 32 focused checks. Queue, suppression and reputation fixtures
survive forced interruption. This remains the single-node service backend. A
separate PostgreSQL profile now proves concurrent migrations, queue leases,
node drain, rolling configuration compatibility, canonical two-node HTTP
acceptance, authenticated SMTP replay, scheduler/delivery and immutable static
control authority plus PostgreSQL-coordinated content reference accounting,
collection and backup/restore. Schema v6 closes shared dynamic reputation and
warmup authority with guarded two-node scheduler evidence. Schema v7 closes
shared service control, health and admission, and schema v8 closes shared
feedback mutation. The S3-compatible adapter and bounded two-node sustained
campaign are implemented; live external-S3 certification and production-scale
multi-node load remain release blockers. PostgreSQL disaster-recovery process-
kill and encrypted backup/restore evidence is complete locally, while a real
production database/vendor recovery drill is not.

DNS plan/apply now has provider-neutral desired state and an official
Cloudflare HTTPS adapter. Deterministic diff/action ordering, unmanaged-record
conflict blocking, mail-host proxy blocking, actual DKIM public-key planning,
PTR separation, mode-0600 exact-zone tokens, plan-hash binding, destructive
approval and body/secret-free durable receipts pass 22 unit and 38 integration
checks. This is offline request-contract evidence, not live API mutation or DNS
propagation evidence; Route 53 is not implemented.

The external portion of the remaining work requires selected infrastructure or
provider authority: certify a real S3-compatible vendor and bucket; deploy a
public host with a stable IP; configure public DNS and provider-controlled PTR;
apply and verify live SPF, DKIM, DMARC, MTA-STS and TLS-RPT; expose public SMTP
and HTTPS endpoints; obtain a fresh signed external open-relay receipt; exercise
real direct-to-MX delivery and relay fallback; exercise public inbound SMTP,
unsubscribe and SSRF-safe signed webhooks; and ingest real provider feedback
from enrolled Google, Yahoo and Microsoft accounts. The local ClamAV 1.5.4
interoperability, five-unit Ubuntu systemd activation/restart/reboot, bounded
sustained load, two-node scheduler race, protocol soak and native fuzz evidence
are complete. None substitutes for the listed public/provider certification.

In the historical baseline, “complete multi-node storage” subsequently meant
live external-service certification, operational encryption/versioning policy
and sustained failure/load proof; the S3-compatible implementation and offline
PostgreSQL lifecycle/disaster-recovery contract are complete.

The ClamAV items in the historical baseline are now superseded at
the local interoperability level. A separately installed ClamAV 1.5.4 daemon
passes clean/EICAR tests in both Kujo runtimes using officially verified CVD
databases with a less-than-48-hour daily signature set and explicit resource
ceilings. Automatic signature-refresh recovery and production-host resource
soak remain deployment evidence rather than passing claims. The Email units
themselves now have local Ubuntu systemd activation/restart/reboot evidence.

The provider-adapter items in the preceding baseline blocker list are now
superseded at the local-contract level. Yahoo CFL exact published reporter
identity, Microsoft JMRP operator-pinned enrolled identity, Microsoft SNDS
operator-export normalization/acquisition boundary, suppression mutation and
destination-scoped Reputation Guard behavior pass deterministic tests. Live
provider enrollment, current SNDS response-format interoperability and public
feedback endpoint evidence remain blockers.

The generated SDK packaging item in the preceding baseline blocker list is now
superseded. Python wheel/source and npm artifacts are version-aligned,
byte-reproducible under a fixed source epoch, install into isolated consumers,
contain licenses and declarations, and emit a schema-valid body-free digest
receipt. Registry publication remains an operator release action.

The manifest-only MCP limitation is now superseded. A Kujo-native loopback
server loads a dedicated owner-only credential and proxies ten declared tools
to the canonical API: transactional submission, body-free trace, suppression
check, domain list/health, reputation, queue status, immutable event query,
deterministic DNS planning and a read-only Doctor projection. Tests prove
idempotent replay, bounded cursor pagination, malformed and oversized request
handling, cross-site/DNS-rebinding denial, conditional-scope denial,
cross-tenant non-disclosure and absence of credential material in logs or
responses. Privileged mutation tools remain excluded.

Raw inbound SMTP, DSN/ARF, DMARC failure, DMARC aggregate, TLS-RPT and provider-observation artifacts now share the exact-hash retention boundary used by outbound content. Collection is bounded, read-only until an exact plan hash is applied, refuses unsafe paths/modes/symlinks, retains fresh provider observations and preserves normalized rows, hashes and content-free receipts after deletion. Thirty-one focused checks cover all six raw-evidence classes and freshness retention.

The scheduling items in that baseline list are now complete for the SQLite
single-node profile: bounded long-lived worker processes, destination/kind
snapshot specificity, direct/relay execution, durable health/restart evidence,
pause/resume/drain control, restart budgets and interrupted-execution quarantine
are implemented and tested. Hardened parent-process units, PostgreSQL service
coordination, a bounded two-node scheduler campaign, and local Ubuntu
activation/restart/reboot are now proven. Remaining supervision work is the
selected production host, public endpoints, provider integrations and
production-scale load; it no longer means operator-invoked one-message outbound
delivery.

SMTP and HTTPS listener certificate/key files are reloaded and validated for each accepted connection; independent tests rotate between two certificates and prove a mismatched rotation fails closed. Durable plan/apply drain/resume state is polled by nonblocking accept workers; tests prove new accepts stop, active workers exit, leases clear and a drained service cannot restart until explicitly resumed. The deterministic MTA-STS policy and DNS id pass local HTTP interoperability checks. Live public HTTPS hosting and policy-fetch proof remain release blockers.

Transport code can reach Internet destinations only when the explicit live environment gate and every persisted readiness gate pass. Open-relay readiness defaults false and can be promoted only through a fresh signed receipt from an operator-pinned external probe. No receipt from a real public listener or live-delivery evidence is checked into this repository, so production readiness remains denied.

The older blocker paragraph's generic “remaining fuzz” item is superseded for
Kujo string/parser boundaries. A deterministic 128-input corpus now covers all
mandated SMTP, MIME, header/address, DKIM canonicalization, DSN, ARF, DMARC and
TLS-RPT parser classes twice in both runtimes, with 2,050 assertions and the
same content-bound digest per runtime. Coverage-guided AddressSanitizer targets
now also exercise arbitrary binary input against the exact bounded gzip and
single-file ZIP runtime primitives, with reviewed valid-path seeds, 64 KiB input
and 256 KiB expansion ceilings, and no crash, timeout or OOM artifact in the
bounded evidence runs. Five VM and five interpreter corpus repetitions plus
120 seconds per native target now pass. Continuous/nightly campaigns and public
infrastructure evidence remain incomplete.

The older generic cross-tenant campaign blocker is also superseded for the
canonical HTTP API. Two independently authenticated tenants are fixture-proven
not to enumerate or reuse one another's domains, health, traces, queue counts,
events, reputation, DNS plans, Doctor state, suppressions, sender identities or
uploaded blobs. Cross-tenant multi-node functional isolation is covered by the
PostgreSQL fixtures; sustained high-volume multi-tenant load remains
incomplete.
