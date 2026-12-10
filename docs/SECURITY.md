# Security model

The [2026-09-06 hardening ledger](../evidence/precert-hardening/README.md)
records reproduced missing-field worker failures, HTTPS lease starvation,
SDK redirect and response-intake defects, and unsafe probe challenge input.
Their regression evidence is bounded; it is not exhaustive security clearance.
The imported VM callback defect is resolved by Kujo `c3522a8`; the
[follow-up ledger](../evidence/runtime-followup/README.md) records its parity
tests and the subsequent DNS, delivery-stage and UTF-8 storage fixes.

The [repository hardening audit](audits/repository-hardening.md) records the
subsequent quarantine, typed string-predicate, HTTPS routing and SDK boundary
regressions. Automatic reputation evaluation holds quarantine even when newer
signals would ordinarily reduce severity. Snapshot writers recheck authoritative
state under their transaction lock; SQLite evaluation uses the same scope
precedence as its delivery guard.
Retained quarantine records remain binding: a later healthy snapshot, a
same-second hash tie or clock regression is not authorization to clear one.
Upgrading can therefore re-enforce quarantines bypassed by older automatic
evaluation. The subsequent [authorized release workflow](QUARANTINE_RELEASE.md)
requires its dedicated scope, a fresh plan hash, immutable audit evidence and
exact historical snapshot coverage. New quarantine remains binding; release
does not clear suppression or ambiguous delivery. SQLite/PostgreSQL tests cover
atomic rollback, caller-owned transaction preservation and process-kill recovery.

SDK constructors reject non-string, empty, whitespace/control-containing and
non-ASCII bearer material before transport, returning the existing
`EMAIL_SDK_CLIENT_INVALID` code without echoing the credential. This prevents
HTTP header-validation exceptions from reflecting secrets into logs. The
TypeScript default transport strictly decodes UTF-8 rather than silently
replacing invalid bytes in an otherwise valid JSON response.

Credential verification additionally checks the existing SHA-256 fingerprint
of the complete token in both SQLite and canonical PostgreSQL snapshots.
Issued tokens exceed bcrypt's input window; truncated, extended or altered
suffixes must not alias a valid token. Bcrypt still verifies exact tokens, and
corrupt verifier material returns a stable denial. SDK response intake bounds
fragment metadata as well as total bytes; Python uses strict UTF-8 and rejects
non-JSON numeric constants. See the
[October 12 audit](audits/repository-hardening-2026-10-12.md) for scoped evidence.
Webhook completion additionally binds the acquired lease expiry, owner, tenant
and SENDING state. A stale worker receives `EMAIL_WEBHOOK_LEASE_LOST` and cannot
overwrite a replacement or claim an uncommitted result. The remote endpoint may
already have accepted the request; stable delivery IDs and at-least-once semantics
remain necessary. Real HTTP and dual-engine lease regressions cover this boundary.

DNS approval binds tenant, zone and execution profile. Legacy unbound receipts
and fixture-to-live replays fail closed. The shared ownership marker does not
authorize deleting another domain's records or PTR records; automatic stale
deletion is restricted to the requested domain's DKIM selector namespace.
SMTP delivery requires a final acceptance-stage result. An early positive
reply cannot mark mail delivered, and ambiguous post-DATA replies cannot
trigger another route. These boundaries have independent loopback regressions.

S3 fixture mode requires the existing explicit test gates and a literal
`127.0.0.1` or `[::1]` endpoint with a valid explicit port. DNS-resolved names
and external addresses are rejected during configuration loading, before
credentials can be sent. Production retains HTTPS and private-destination
denial.

The [December hardening audit](audits/repository-hardening-2026-12-09.md)
records SQLite state protection, credential lifecycle and SMTP session
checks. SMTP submission rechecks current authority before acceptance or
replay. The runtime TLS handshake remains separately bounded by socket
timeouts.

## Threat model

Normalized feedback ingestion rejects unknown or cross-tenant message bindings and recipient/hash mismatches before opening its mutation transaction. The loopback HTTP entry point requires a dedicated tenant-bound `email:feedback:ingest` bearer scope, rejects tenant overrides and unknown fields, requires canonical base64, caps both encoded and decoded artifacts, and uses intrinsic report identities for replay safety. Retained inbound ingestion additionally requires an exact tenant-owned mode-0600 source with matching size/hash, strict bounded `multipart/report` structure, a null RFC 3464 DSN return path and persisted aligned passing DMARC, DKIM or SPF authentication; raw authentication and evidence MIME bodies are never returned. Complaint persistence and normal machine output omit plaintext recipient addresses; report-derived evidence identifiers contain only SHA-256 digests. Yahoo CFL adds its provider-published exact envelope/DKIM identity and Microsoft JMRP adds operator-pinned enrolled envelope/From/DKIM identities; both bind the configured recipient and owned sending domain before mutation. Live enrollment evidence remains required before accepting production Internet reports.

Assets are tenant data, credentials, DKIM keys, queue integrity, sending reputation, DNS state and recipient privacy. Trust boundaries include Internet SMTP, submission/API/MCP credentials, DNS/provider APIs, relay/provider feedback, webhook destinations, storage and operator processes.

Google Postmaster credentials are accepted only from a bounded regular
non-symlink JSON file with exact mode 0600 and an exact one-field schema. The
token is held only for the verified HTTPS request and never emitted through
CLI, status, trace, schemas, or RunLedger evidence. Requests deny private
destinations, pin DNS, disable redirects, cap response size and pagination, and
store raw responses as mode-0600 evidence. Provider observations are advisory
inputs that may tighten delivery but never clear a local quarantine. Provider
unavailability does not enter SMTP protocol correctness or authorization paths.

Cloudflare DNS credentials use a separate exact two-field, bounded,
non-symlink mode-0600 file. Zone identifiers accept only URL-safe identifier
characters; tokens reject line breaks and never enter CLI arguments or output.
API calls use verified HTTPS, pinned public DNS, no redirects, private-address
denial and bounded response/pagination limits. Plans do not mutate. Apply is
bound to an exact hash and live gate; deletions require a second approval and
only ownership-marked records can be deleted. Unmanaged conflicts and proxied
mail hosts fail closed. A durable receipt is written before the first request;
crash or transport ambiguity blocks replay rather than risking an unseen
duplicate mutation.

Threats include open relay, credential/key theft, cross-tenant access, DNS takeover/misconfiguration, SMTP/MIME parser exploit, slowloris and resource exhaustion, queue flooding, attachment/decompression bombs, SSRF/DNS rebinding, command/path/log injection, secret leakage, TLS downgrade/certificate mismatch, replay/forged webhooks, unauthorized unsuppression, reputation poisoning, provider credential abuse and supply-chain compromise.

The public-capable HTTPS profile is disabled by default and keeps transport
policy outside endpoint handlers. It requires TLS 1.2+, validates and reloads
the certificate/key pair before each handshake, applies socket read/write and
session ceilings, caps workers and per-IP active/minute admission with atomic
expiring SQLite slots, and accepts one strictly framed HTTP/1.1 request per
connection. Transfer coding, duplicate headers, obs-fold, control octets,
pipelining, oversized heads/bodies and unauthorized upload bodies fail before
expensive processing. Raw uploads are preflight-authorized and streamed to a
mode-0600 spool. Tests independently exercise simultaneous clients, slow
headers, absolute session expiry despite trickle traffic, legacy TLS refusal,
mismatched key rotation, deterministic drain/resume
and process-kill lease expiry. This proves the implementation boundary, not a
live public deployment or complete system readiness.

RFC 8314 implicit TLS is submission-only and completes before any SMTP
greeting. Plaintext or malformed handshakes are contained to the connection,
receive no SMTP banner, and cannot terminate the serial or bounded service
listener. AUTH remains tenant- and scope-bound after the handshake.

Implemented controls include a versioned SMTP session state machine with separate inbound/submission modes, deterministic local-recipient relay authorization, encrypted AUTH handoff, post-STARTTLS state reset, command/recipient/DATA/MAIL-parameter bounds and a nine-scenario open-relay negative matrix. A separately runnable Kujo probe repeats those scenarios from a public source using fresh bounded sessions and never sends `DATA`. Its canonical receipt is exact-shape RSA-SHA256 signed, bound to a one-hour challenge plus tenant/domain/host/port and operator-pinned probe key, limited to 24-hour readiness, stored mode 0600 and rejected on acceptance, tamper, replay conflict, expiry, local/private source or binding mismatch. Doctor and both live transport paths require the fresh immutable receipt rather than a mutable boolean alone. The fixture listener is loopback/environment-gated, TLS 1.2+, peer-attributed, explicitly timed out, cross-tenant fail-closed and independently proven to reject an external relay before accepting a local recipient; raw evidence is mode 0600 and CLI inspection is body-free. Its submission profile advertises AUTH only after STARTTLS, strictly decodes PLAIN/LOGIN as base64 UTF-8, reuses tenant-bound bcrypt credentials, requires transactional-send scope, rejects revoked/expired credentials, caps failed attempts, authorizes the envelope sender against the tenant and applies suppression before queue insertion. Secret values are never returned in connection receipts or ordinary logs. SMTP reply reads are bounded and partial-read-safe; message handling rejects header injection, allowlists generated list headers, applies dot stuffing/unstuffing and enforces byte-accurate message/reply limits. Outbound transport requires exact STARTTLS advertisement, certificate/hostname verification and post-upgrade EHLO. RFC 6376 relaxed DKIM canonicalization, RFC 8301 RSA-SHA256-only signing, mandatory From coverage, pre-queue suppression, fail-closed message-kind/consent/unsubscribe policy, stable reason codes, SQLite transactions/WAL, idempotent submission identity, scoped MCP manifest, private state exclusion, body-free trace, loopback-only fixture delivery and readiness gates block unsafe Internet operation. One-click URLs contain a message/recipient-bound HMAC capability rather than recipient data; only its hash is stored, POST media type/body/size are exact, replay is idempotent and arbitrary-recipient CLI mutation is disabled. HTTP credentials are tenant-bound, bcrypt-hashed, expirable, revocable, scope-checked and created through explicit plan/apply; the one-time secret is written to a mode-0600 file and never enters machine output. HTTP request bodies are capped in Kujo core before route dispatch, sender domains are tenant-authorized and trace/suppression reads are tenant-scoped.

Webhook and unsubscribe HMAC secrets use a common managed lifecycle. Creation
refuses existing paths and symlinks, writes a new owner-only file, stores only
its path and SHA-256 fingerprint, and validates type, exact mode, bounded size
and fingerprint before use or activation. Rotation permits only one `NEXT` or
`GRACE` transition at a time. Webhooks dual-sign with independently identified
active and grace keys; missing, corrupt or ambiguous key state fails closed.
Unsubscribe links bind the exact key ID at acceptance, and retirement is
denied while live queue work references a grace key. Retirement records a
bounded audit reason but never deletes key material automatically. Ordinary
machine output excludes secret paths, secret bytes and audit-reason text.

HTTPS slow-peer enforcement records a deterministic internal timeout reason even
when the expired TLS transport cannot carry a best-effort HTTP 408. Tests bind
the security assertion to the durable service receipt and separately validate
the 408 wire response whenever the stream remains writable.

Raw HTTP attachments use a separate `email:blob:write` scope. Credential,
filename, content type, idempotency and declared-size checks run before body
intake. Kujo streams through 64 KiB memory into an effective-user-owned
descriptor-relative spool, and Email rechecks mode, exact size and SHA-256
before atomic no-replace publication with explicit unlink, directory-sync and
inode-identity verification. Upload identities are tenant-bound, payload-bound,
expire while available and can be consumed only by one stable submission.
Process-killed partial spools require an age-gated exact-plan collection
receipt; paths and content never enter API, SDK, trace or collection output.

Webhook configuration is plan-only until explicit apply. Signing secrets are generated into mode-0600 files and ordinary output contains only a SHA-256 fingerprint. Every immutable event match creates one idempotent durable delivery. Payloads are canonical, body-free event envelopes signed over a versioned timestamp/delivery/body-digest contract; the delivery ID is also the idempotency key. Worker leases, bounded deterministic retries and terminal dead-letter state survive worker loss. Production callbacks require HTTPS, refuse URL credentials/query/fragment syntax, force private/link-local destination denial that cannot be bypassed by the global private-network override, pin validated DNS answers, refuse redirects, limit response bodies to 64 KiB and never retain response bodies. A separately gated loopback-only mode exists solely for offline interoperability tests. Independent fixtures prove signatures, retry/replay behavior, redirect refusal, policy-blocked private destinations and inbound SMTP event routing.

Suppression removal is available only through the authenticated API with `email:suppression:remove`; ordinary send/read credentials are denied. A nonempty bounded audit reason is mandatory, tenant scope is fixed by the credential, successful mutation and its immutable actor/action/target/reason evidence are committed together, and replay against an already-absent record is non-mutating.

DKIM selector rotation is fail-closed: new 2048-bit keys are written atomically at mode 0600, only public DNS values/fingerprints enter machine output, exact DNS matching is required before activation, previous active keys enter grace, and retirement requires a persisted audit reason. Outbound serialization refuses to proceed without exactly one active selector and reads the private key only for signing; normal delivery output contains only selector/fingerprint/body hash. Test-only DNS observations require an explicit environment gate.

Outbound IP-pool selection is enforced at the TCP socket: a selected active pool must resolve to an active address, the address must be a unicast IP literal, and Kujo binds it before connecting. Source family mismatches and unavailable local addresses fail closed. Receipts contain only the selected pool/address, never interface credentials or key material.

SMTP DATA crosses a retained-handle spool boundary. Kujo creates the temporary inode mode 0600 before content, refuses group/other-writable parent directories, enforces the message ceiling before each write, hashes incrementally, verifies the retained inode before no-overwrite publication and returns explicit directory-durability/temporary-cleanup facts. Email refuses an unverified publication. Old unreferenced temporary or published files are not removed at service startup: `server spool-recover` classifies reference and age in a read-only deterministic plan, then an explicit `--apply` atomically renames eligible files into a mode-0700 quarantine and records body-free evidence. A planned filesystem rename is reconciled after process interruption. Network command and DATA framing is raw-octet safe across partial reads, dot unstuffing and spooling; non-ASCII/control command octets fail closed. Inbound advertises and accepts `8BITMIME` only after the bounded post-spool identity/Base64/quoted-printable decoder and charset policy passed VM/interpreter and TCP/TLS evidence; unsupported binary transfer still fails closed because `BINARYMIME`/CHUNKING is absent. Outbound serialization deterministically selects `7bit` or `8bit`, declares the matching `MAIL FROM BODY` parameter and refuses an 8-bit message before `MAIL FROM` when the peer omits `8BITMIME`.

The IMF boundary is ASCII-only while SMTPUTF8/RFC 6532 remain unsupported.
Raw non-ASCII header octets are rejected after spooling and before acceptance;
UTF-8 display text must use bounded RFC 2047 words. Encoded words are denied in
addr-specs and quoted strings, each word is capped at 75 characters, generated
lines at 76 octets, header values at 8 KiB, address lists at 100 mailboxes and
comments at eight levels. Local-part case is preserved rather than silently
rewritten, while domains alone are canonicalized to lowercase.

SMTPUTF8 is an explicit unsupported capability, not an accidental parser edge. EHLO never advertises it. Valid UTF-8 in a reverse path, forward path or `SMTPUTF8` MAIL parameter receives the RFC 6531 `X.6.7` class response without acceptance; unrelated invalid command octets retain the malformed-command failure. HTTP/SDK normalization and both outbound serializers reject internationalized envelope addresses before persistence or network execution. Internationalized bodies remain independently governed by `8BITMIME` and MIME charset policy.

Referenced inbound SMTP, DSN/ARF, DMARC failure, DMARC aggregate, TLS-RPT and provider raw evidence is deleted only through the same bounded exact-hash plan/apply collector as outbound content. Nested evidence directories and every file must be private, regular and non-symlinked; exact paths are never returned. Fresh provider observations are retained. Apply revalidates reference ownership, mode, size and digest, records a durable content-free receipt and clears only the raw path while leaving normalized facts and evidence identifiers available for diagnostics.

Inbound MIME parsing rejects oversized headers/lines/values, header and part floods, excessive nesting, duplicate interpretation-sensitive headers, unsupported or malformed transfer encodings, unterminated multipart bodies and traversal-style filenames. The production file-range path streams strict Base64 and quoted-printable decoding with a 64 KiB input buffer, 76-byte encoded-line ceiling, 26.22 MB decoded-content ceiling, incremental SHA-256 and a 32-byte inspection prefix that is discarded before persistence. It validates `us-ascii` and UTF-8 claims, rejects NUL in text, detects common executable/archive/PDF/image signatures and quarantines unsafe mismatches, embedded messages, unsupported charsets, opaque application content and every attachment until a real scanner adapter clears it. Normal results contain only sizes, hashes, class, policy and reason codes. Archives are never expanded and HTML is never rendered or sanitized. This deterministic layer is not antivirus; a mature external malware scanner remains required before quarantined attachments can be released.

DSN and ARF field parsers enforce report/line/field/recipient bounds, required singleton fields, enhanced-status syntax and source-IP syntax. Full-MIME extraction bounds input to 4 MiB, requires exact report type, part order/count, one machine-part content type, 7bit machine encoding, a closing boundary and a single valid From mailbox. ARF requires one nonempty User-Agent and Version 1. ARF output hashes recipient identity and excludes both the raw report and recipient address; DSN output retains the recipient needed for suppression but references raw evidence externally. Both formats share the same transactional tenant/message binding, suppression, reputation and mode-0600 raw-evidence path across CLI, authenticated HTTP and authenticated retained-inbound ingestion. Provider-specific trust allowlists remain separate work.

Inbound TLS-RPT JSON is capped at 1 MiB with bounded policies, failure details and string fields. Counts cannot be negative, detailed failures cannot exceed the reported failure total, policy domains must belong to the credential-bound ingesting tenant, duplicate reports are idempotent, ordinary output omits raw details and the original report is kept in a mode-0600 evidence file. The same canonical ingestion transaction is used by local files and the scoped HTTP endpoint.

MTA-STS policy generation validates domain labels, mode and a bounded 1-day to 1-year cache lifetime. The DNS id is derived from the exact policy bytes, and the local service returns policy content only for the configured `mta-sts.<domain>` Host. This does not replace public HTTPS certificate and deployment verification.

The explicitly enabled SMTP services cap concurrent Kujo workers at 128, use independent SQLite/WAL connections, derive peer IP/port from the accepted socket, serialize per-IP active/rate admission through expiring leases and return deterministic 421 denials. Retained admission events are bounded to one hour; active leases are removed on clean close and expire after the configured session ceiling after a crash. Tests prove simultaneous inbound persistence, simultaneous authenticated submission queueing, same-IP concurrency denial, receive-time streaming before the DATA terminator, raw-octet preservation, non-ASCII command rejection, exact dot unstuffing, line-limit rejection, bounded file-range MIME transfer decoding/content quarantine, inbound SPF/DKIM/DMARC enforcement and plan/apply crash-spool reconciliation. Inbound and outbound `8BITMIME`, per-connection certificate reload, service drain/resume, socket-bound pre-accept SPF and raw-spool DKIM observation are independently tested.

Cluster scheduling treats Reputation Guard capacity as a security boundary. Schema-v6 decisions are made inside the leased queue transaction while holding a PostgreSQL tenant/domain advisory lock. A canonical execution cannot start without a durable reservation, and every defer, result or recovery path clears it. Provider observation JSON is size-bounded, structurally validated after storage, bound to the active tenant/domain and allowed only to tighten policy. Malformed stored snapshots, warmup results or observations fail closed. Guard receipts contain no recipient, body or credential material. Schema v8 makes DSN, ARF, unsubscribe and report mutation atomic in PostgreSQL, binds domains and message recipients to the tenant, hashes complaint recipients, stores bounded raw evidence in shared CAS and rejects cross-tenant or identity-conflicting replay.

Outbound HTTP acceptance binds an idempotency key to the canonical request digest and atomically persists one parent, its private content blobs and per-recipient queue identities. A mismatched replay fails with `EMAIL_IDEMPOTENCY_CONFLICT`. On pre-commit policy failure, newly created blobs are removed. Delivery builds bounded multipart/Base64 and SMTP DATA artifacts from exact file ranges, computes the DKIM body hash without loading the body, and reuses the immutable mode-0600 wire artifact on retry. Independent Python and OpenSSL checks prove attachment fidelity, BCC privacy and signature validity. Direct and authenticated-relay delivery have fail-closed process-kill recovery: every network execution is recorded first and an expired in-flight execution is quarantined. Real process-kill tests stop both transports after the full SMTP DATA body reached an independent server but before its final reply; recovery preserves exactly one `INTERRUPTED` execution, no completed attempt and no blind replay. Separate real kills during partial inbound headers and a multi-line partial body retain only a bounded mode-0600 private spool, create no inbound row, and require deterministic plan/apply quarantine before restart. Retained outbound blob, MIME and wire deletion is terminal-state and age gated, bounded to explicit deterministic plans, requires the exact plan hash on apply, rejects symlinks/unsafe modes/reference conflicts, revalidates each SHA-256 before unlink, preserves content-free lifecycle facts and reconciles a process stop between unlink and database completion. Plans and receipts never emit content or local paths. Bounded HTTP upload interruption recovery is independently exercised. Remaining deployment and certification controls are listed in [PRODUCTION_READINESS.md](PRODUCTION_READINESS.md). The webhook dispatcher is now a bounded supervised single-node service: children receive only filesystem, environment, network-client, database and clock capabilities; they do not inherit ambient environment; private-network access is injected only behind a deterministic test gate; output is capped and contract-validated; health/control state is body-free; and an independently killed child is retried after its durable lease expires with the same delivery ID. Managed secret rotation and bounded local service tests are implemented; public deployment and production capacity remain unverified. Feedback ingestion uses the bounded native HTTPS profile and the provider origin checks described above. TLS-RPT is not connected to automated Reputation Guard decisions. A bounded single-node scheduler likewise confines every child to the minimum Kujo capabilities, refuses ordinary direct worker invocation, denies private destinations except through a fixture-only escape incompatible with live delivery, and persists restart/heartbeat evidence; public HTTPS, live DKIM DNS/backup-restore, production capacity and long-duration soak gates remain open. Live transport is disabled unless an operator sets the explicit gate and applies an owned-lease plan; this does not make the current build production ready or safe for general Internet exposure.


## Abuse model

### Inbound SPF boundary

The production inbound service evaluates SPF at `MAIL FROM`, before RCPT or DATA. The evaluator is bounded to ten DNS-causing terms, two void responses, ten recursive policies, ten MX/PTR hosts, 64 records per response and 128 trace facts. It binds the identity to the envelope sender (or HELO for a null reverse path), the client to socket metadata, and macro context to the actual SMTP session; none is accepted from a message header. Macro output must form a bounded DNS name, `%{p}` performs at most ten forward confirmations, and repeated macros remain subject to the global term ceiling. Publisher `exp` text is capped at 512 ASCII bytes, rejects CR/LF, is explicitly source-labeled and is never authoritative policy. DNS failure defers, malformed policy fails closed, and an SPF fail is rejected with enhanced status `5.7.23`. Accepted observations are body-free and persist only normalized DNS facts plus an evidence reference. DKIM and DMARC are evaluated later against the bounded raw-spool/header evidence before final acceptance.

### Inbound DKIM boundary

Inbound DKIM runs only after the DATA spool is atomically published and bounded MIME headers are parsed, but before the final SMTP acceptance reply. It caps signatures at eight, tags at 32, signed headers at 64, TXT records at eight and values at explicit byte ceilings. Raw bodies are canonicalized and hashed through a filesystem-read-gated 64 KiB streaming Kujo primitive; they are never copied into the verifier's active model. The verifier accepts only RSA-SHA256 relaxed/relaxed, requires From coverage, selects repeated headers bottom-up, denies partial-body `l=`, bounds timestamp skew, rejects revoked/malformed/weak keys, and permits a valid signature to win across multiple candidates. DNS fixtures require the same explicit test-only environment gate as SPF. Persisted observations exclude the signature, public-key PEM and DNS `p=` value; they retain only domain, selector, key strength/fingerprint, stable codes and an evidence reference. DKIM results feed the deterministic DMARC gate rather than directly deciding acceptance.

### Inbound DMARC boundary

Inbound DMARC runs after bounded MIME header parsing and DKIM verification but before the final SMTP reply. It requires exactly one syntactically safe RFC5322.From domain, performs RFC 9989 policy discovery through at most eight DNS Tree Walk queries, distinguishes NXDOMAIN from NODATA for `np` versus `sp`, and caps the global cache, per-answer record count and trace facts. SPF alignment uses the authenticated RFC5321 identity; DKIM alignment considers each valid signature independently. `psd` and `t=y` semantics are explicit, obsolete `pct` is ignored, and malformed or temporary DNS policy states fail closed. Reject returns `550 5.7.1`; DNS temporary failure returns `451 4.7.1`; quarantine retains the private spool and emits `email.quarantined`. Reject/defer persist only body-free metadata/authentication evidence and remove the raw spool. Policy TXT values and key material never enter normal output. Live public interoperability and deployment-host ClamAV supervision remain production blockers. Current-signature local adapter interoperability has separate retained evidence.


Authentication alone does not make an authorized sender safe. Every tenant,
sending domain and API/SMTP credential now receives versioned conservative
5-minute and hourly recipient ceilings. The exact authenticated credential,
tenant, sender domain and each destination domain are checked and reserved in
one immediate SQLite transaction before queue insertion; concurrent workers
cannot oversubscribe a bucket, idempotent replay is free, and denial persists a
body-free evidence fact with `EMAIL_SEND_LIMIT_EXCEEDED`. Plan-hash-bound
operator changes require explicit apply and an audit reason. Reputation Guard
still independently enforces domain-hour delivery rate, concurrency, warmup
and quarantine. Complaint/bounce-triggered Guard transitions, From-domain
enforcement, pool isolation and revocation are implemented. Production
source-IP operational proof and broader velocity-anomaly models remain
incomplete. The two-node HTTP acceptance race proves shared exact quota
reservation; sustained load and multi-node SMTP delivery remain incomplete.

### PostgreSQL coordination trust boundary

The cluster database URL is a secret accepted only through an owner-only
regular non-symlink file. A bounded CA bundle is loaded through a separate
owner-only regular non-symlink file. Kujo forces PostgreSQL TLS 1.2+, peer-chain
verification and hostname verification and returns connection failures without
driver text or input material. A URL-provided `sslmode=disable` cannot weaken
the connector. Plaintext is restricted to a double-gated test environment and
loopback URL. Neither URL, password, CA, local path nor certificate text is
emitted in CLI or event output. Nodes bind
to an exact published configuration digest, require fresh heartbeats and lose
claim authority while draining. PostgreSQL row locks prevent concurrent claims;
lease owner and expiry predicates prevent stale result writes. A network-start
fact is recorded before transport so crash recovery quarantines ambiguous work
instead of risking a duplicate. Queue rows retain tenant identity and an opaque
content reference only. HTTP acceptance also performs shared suppression before
queue insertion, binds idempotency to the payload and exact configuration
digest, and reserves quota atomically. Suppression removal requires a scoped
credential, audit reason and immutable PostgreSQL audit record. Immutable
control snapshots authorize credentials/policy, and schema-v6 guard state
authorizes scheduler capacity across nodes. Database role isolation, shared
service control and feedback mutation are covered by later PostgreSQL schemas;
sustained adversarial load remains deployment work before this boundary is
production-ready.

Database disaster recovery adds a separate privileged boundary. `pg_dump`,
`pg_restore` and `psql` must be absolute non-symlink executables without a
group/other write bit and inherit only a
private libpq service-file reference, fixed service name, application name and
connection timeout. Credentials are never placed in argv. Email validates the
service-file mode and TLS policy, proves its connection identity matches the
already-authoritative Kujo connection, and binds backup to an exported snapshot.
Archives and receipts are exact-scope mode-0600 files under a mode-0700 root;
plaintext exists only as bounded staging and is authenticated-encrypted before
publication. Restore requires an empty database and one transaction. Process
death after commit cannot trigger a blind restore: exact state requires an
explicit reconciliation plan. The remaining risks are operator key loss,
malicious privileged PostgreSQL client binaries, off-host archive compromise
and untested production RPO/RTO; deployment policy must pin/patch executables,
separate keys from archives and perform recurring restore drills.

### Shared blob-store trust boundary

Tenant directories are staged beneath the private objects root, set to 0700,
then published atomically without replacing an existing destination. A losing
writer removes only its own empty staging directory and validates the winner;
it never repairs permissions on an existing tenant directory. Restricted
callers that create a new tenant directory need filesystem-read,
filesystem-write and filesystem-delete (atomic rename/empty staging cleanup).
Existing tenant access does not acquire additional capabilities. A process
kill before publication can leave an empty `.tenant-*` directory under the
private objects root; it contains no message content and is not a tenant.
Do not remove staging directories while publishers are active.

The optional shared-filesystem CAS accepts only an absolute initialized root,
exact mode-0700 directories and mode-0600 regular non-symlink sources/objects.
Tenant identifiers are hashed into separate directories; references contain
only a lowercase SHA-256 digest. Every read revalidates tenant, reference,
declared size, mode and full content hash. Publication uses a bounded private
spool and atomic no-replace finish, so a concurrent collision is accepted only
after verifying the winner. CLI schemas exclude roots, source paths, internal
paths and content. These controls do not prove the security or durability of a
particular network filesystem. PostgreSQL schema v5 supplies global reference
accounting, grace-bounded orphan recovery and exact-hash collection for this
profile. Encrypted-at-rest deployment policy, a certified production object
store and sustained multi-node authorization/load remain open production gates.

### Malware-scanner trust boundary

Scanner-required messages are sent only to a loopback ClamAV `clamd` socket
after private-file mode, size, hash and symlink checks. Non-loopback
destinations, invalid configuration, timeouts, truncated/oversized/malformed
replies and daemon failure all retain the message in quarantine. A clean result
cannot clear an independent MIME-policy reason. ClamAV TCP is unauthenticated,
so the daemon must remain local and separately supervised. Signature freshness
and daemon resource limits are explicit operational readiness checks rather
than assumptions in the SMTP correctness path. The checked-in certification
receipt proves a real ClamAV 1.5.4 daemon accepted the bounded adapter protocol
with officially verified current CVD databases and identical VM/interpreter
clean and EICAR decisions. It exposes neither content nor local paths. Linux
service activation and ongoing refresh supervision remain deployment gates.

### Deterministic protocol fuzz campaign

`tests/protocol_fuzz_test.kujo` derives 128 bounded inputs from a versioned
seed and exercises every mandated protocol parser class without external
network access. It repeats the corpus in-process, bounds serialized MIME output,
and emits a content-bound digest that must match in the VM and interpreter.
This closes the deterministic Kujo-level campaign; native binary-input fuzzing
and sustained coverage-guided soak remain release work.

### Tenant isolation campaign

`tests/tenant_isolation_integration.sh` provisions two unrelated credentials
and proves non-disclosure across every canonical read-only API, trace, queue,
events, suppression, sender authorization and uploaded-blob reuse. Cross-tenant
lookups return the same unknown-resource codes as absence, and ordinary outputs
and logs contain no fixture bodies. This closes the bounded API authorization
campaign; multi-node and sustained-load isolation remain release work.
