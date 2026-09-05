# Production readiness assessment

Verdict: **NOT READY FOR PRODUCTION OR INTERNET EXPOSURE**.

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

The 2026-09-05 bounded performance slice supplies the first schema-validated
end-to-end measurement, but it confirms rather than clears the load blocker.
On the recorded 12-logical-CPU x86-64 macOS host, eight HTTPS submissions at
concurrency two achieved 0.192 accepted messages/s with 10.88-second p95
latency and 165,392 KiB peak service RSS; inbound STARTTLS SMTP achieved 0.815
messages/s with 874 ms p95 and 115,576 KiB peak RSS. Eight durable queue
lease/result pairs, including two fresh CLI processes per pair, achieved 0.133
pairs/s. All operations and persisted cardinalities were correct with zero
request errors, and Muzzle/Eval passed. An exploratory 32-message run exceeded
the fixed 120-second scheduler bound. These results are not production-capacity
evidence: worker/authentication/runtime startup, database serialization and
host process pressure require profiling and optimization before medium or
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
cluster-canonical. Sustained load remains unproven. Shared service-control state
is closed by schema v7.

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
The only shared body
backend is a filesystem CAS, and no sustained production multi-node load
campaign exists.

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
feedback mutation. The S3-compatible adapter is implemented; live external-S3
certification, full PostgreSQL disaster recovery and sustained multi-node load
remain release blockers.

DNS plan/apply now has provider-neutral desired state and an official
Cloudflare HTTPS adapter. Deterministic diff/action ordering, unmanaged-record
conflict blocking, mail-host proxy blocking, actual DKIM public-key planning,
PTR separation, mode-0600 exact-zone tokens, plan-hash binding, destructive
approval and body/secret-free durable receipts pass 22 unit and 38 integration
checks. This is offline request-contract evidence, not live API mutation or DNS
propagation evidence; Route 53 is not implemented.

Blocking incomplete work: deploy and supervise a real ClamAV instance and retain current-signature interoperability evidence; activate, validate, reboot-test and soak the provided hardened systemd services on Linux; produce live public-listener evidence; run the external relay probe against that listener and retain its signed receipt; deploy the scoped feedback API through the implemented HTTPS service and add provider-specific origin adapters; add live DKIM propagation/backup/restore proof; add live SPF authorization proof; sustain-load and publicly exercise the SSRF-safe webhook dispatcher; complete multi-node storage and remaining long-soak fuzz/load/live DNS/direct-delivery evidence. The Kujo-native ClamAV INSTREAM adapter and fail-closed SMTP/MIME policy integration are complete with deterministic protocol fixtures; this is not evidence that an installed production scanner has current signatures or safe operational limits. Hardened external systemd definitions, least-privilege boundaries, versioned inventory, explicit gates and bounded drain/wait helper are complete with 60 static/behavioral checks across five services; this is not live Linux activation evidence. The supervised single-node webhook dispatcher adds 14 deterministic unit checks and 29 integration/crash checks covering simultaneous signed delivery, bounded child capabilities/output, persistent health, plan/apply pause/resume/drain and killed-child lease-expiry retry. This is not sustained-load or live public-destination evidence. Canonical `kujo doctor email` profile integration and supervised single-node destination scheduling are complete, while remaining live infrastructure/provider checks are still bounded by missing public evidence. Complete multi-recipient submission, private blob persistence, bounded deterministic multipart/Base64 generation, streaming DKIM signing, immutable retryable SMTP DATA, retained outbound and inbound/provider evidence plan/apply collection with crash reconciliation, bounded streaming attachment upload, native concurrent HTTPS and independent MIME/OpenSSL verification are implemented and tested. Real `SIGKILL` campaigns now cover partial inbound headers, a multi-line partial body, direct post-DATA ambiguity and authenticated-relay post-DATA ambiguity; retained mode-0600 inbound spools are plan/apply quarantined and outbound executions become body-free `INTERRUPTED` evidence with no blind retry. RFC 9990 aggregate and RFC 9991 failure-report interoperability, socket-bound pre-accept SPF, bounded MIME transfer decoding/content quarantine, inbound DKIM verification, RFC 9989 enforcement, recursive SPF, inbound/outbound `8BITMIME`, certificate reload and durable drain/resume are implemented and tested.

In that baseline blocker paragraph, “complete multi-node storage” now means
live external-service certification, operational encryption/versioning policy
and sustained failure/load proof; the S3-compatible implementation and offline
PostgreSQL lifecycle/disaster-recovery contract are complete.

The ClamAV items in that historical blocker paragraph are now superseded at
the local interoperability level. A separately installed ClamAV 1.5.4 daemon
passes clean/EICAR tests in both Kujo runtimes using officially verified CVD
databases with a less-than-48-hour daily signature set and explicit resource
ceilings. Linux unit activation, automatic refresh recovery and soak remain
deployment evidence rather than passing claims.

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
are implemented and tested. Remaining service-supervision work means external
parent-process deployment units, multi-node coordination, sustained load and
live public evidence; it no longer means operator-invoked one-message outbound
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
bounded evidence runs. Long-duration continuous fuzz soak, sustained load and
live infrastructure evidence remain incomplete.

The older generic cross-tenant campaign blocker is also superseded for the
canonical HTTP API. Two independently authenticated tenants are fixture-proven
not to enumerate or reuse one another's domains, health, traces, queue counts,
events, reputation, DNS plans, Doctor state, suppressions, sender identities or
uploaded blobs. Sustained multi-tenant load and multi-node isolation remain
incomplete.
