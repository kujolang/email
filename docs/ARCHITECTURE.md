# Architecture

Current storage versions are SQLite 41 and PostgreSQL 9. The
[quarantine-release contract](QUARANTINE_RELEASE.md) defines the shared Kujo
operator authority, exact snapshot coverage and upgrade/restore restrictions.
The schema-v5–v8 descriptions below identify when individual authorities were
introduced; they are not the current schema version.

Native HTTPS workers finish bounded body intake before acquiring the service
mutation lease. Raw uploads still authorize metadata before spooling, then
recheck authorization during adoption under the lease. A stalled body consumes
only its bounded connection slot; it no longer serializes other mutations.
Caught dispatch errors roll back an open transaction and release the lease.

Outbound acceptance binds each idempotency key to a canonical request digest,
atomically creates one parent plus independently queued recipient identities,
and stores body/attachment blobs privately. Large HTTP attachments first pass
a metadata-only authorization callback, stream through fixed memory into a
private spool, and use atomic no-replace publication. The resulting tenant-
bound opaque upload can be consumed by exactly one stable submission without
loading content into the VM. Aged process-interruption residue joins the same
bounded exact-plan artifact lifecycle. Deterministic MIME and SMTP DATA
artifacts are built with bounded native file-range transforms and reused exactly
on retry; Python MIME parsing and OpenSSL signature verification are independent
oracles for attachment fidelity, BCC privacy, and DKIM correctness.

Normalized DSN/ARF ingestion binds each report to a tenant-owned message and recipient before transactionally persisting feedback, applying suppression/state changes and emitting immutable events. Retained inbound SMTP messages add a bounded MIME and origin-authentication boundary: RFC 3464 DSNs require `multipart/report; report-type=delivery-status` plus a null return path, while RFC 5965 ARF and RFC 9991 failure reports require `report-type=feedback-report`; each source must remain a tenant-owned mode-0600 exact-hash artifact and pass persisted aligned DMARC, DKIM or SPF authentication before canonical ingestion. Complaint rows and machine output retain only recipient hashes. Public provider-specific origin adapters remain an incomplete boundary.

SMTPUTF8 is currently a deliberate protocol boundary: it is never advertised, internationalized reverse and forward paths receive RFC 6531 `X.6.7` failures, and every submission/outbound serializer rejects those envelope addresses before persistence or delivery. Ordinary UTF-8 MIME bodies remain governed by the separate `8BITMIME` contract without claiming internationalized-address support.

SMTP submission supports both RFC 3207 STARTTLS and RFC 8314 implicit TLS. In
implicit mode the TLS handshake completes before any SMTP greeting, port 465
is the default when no port is specified, inbound profiles reject the mode,
and clients must still issue EHLO and scoped AUTH after the handshake.

Kujo Email separates a versioned control plane from a bounded data plane. Both consume the same canonical models and emit immutable events.

```text
Control: tenants/domains/credentials/DNS/policy/routes/pools/suppression/reputation
                                  |
                         canonical contracts
                                  |
Data: submit -> validate -> policy -> suppression -> durable queue -> guard -> transport
```

The implemented foundation is Kujo source. `src/core.kujo` contains deterministic policy, retry, queue-result and lease-recovery decisions, DNS planning/verification, TLS readiness, provider grouping and Doctor readiness. `src/imf.kujo` is the bounded RFC 5322/RFC 6854/RFC 2047 lexical boundary for addresses, groups, identifiers, dates and encoded words; it preserves local-part case, canonicalizes domains and exposes versioned reason codes. `src/reputation.kujo` is the explicit Reputation Guard/warmup/IP-pool policy subsystem: it normalizes ppm/velocity inputs, emits multi-reason transitions, computes rate/concurrency ceilings, requires conservative recovery/manual quarantine release, advances or regresses warmup from observed health, validates source addresses, selects pools deterministically and exposes a delivery guard. `src/auth_policy.kujo` performs fail-closed SPF static analysis and RFC 9989 DMARC record/alignment parsing; `src/spf.kujo` performs bounded recursive live/fixture SPF and `src/dmarc.kujo` performs bounded live/fixture DNS Tree Walk discovery plus post-DATA disposition. `src/credential_auth.kujo` is the shared tenant/scope/revocation/expiry/password contract used by HTTP and SMTP submission. `src/unsubscribe.kujo` derives recipient/message-bound HMAC capability URLs, generates the two RFC 8058 headers, validates the exact bounded POST contract and never places recipient data in the URL. `src/smtp.kujo` contains the bounded SMTP reply parser/classifier, CRLF/header-injection controls, byte-accurate size accounting, allowlisted one-click headers, dot stuffing, RFC 2047 encoding/folding, deterministic message serialization and STARTTLS delivery plans/client. `src/inbound_smtp.kujo` contains the versioned inbound/submission state machine, STARTTLS and AUTH handoff states, separate relay and sender authorization, command/recipient/DATA/MAIL-parameter bounds and deterministic dot unstuffing. `src/smtp_server.kujo` connects that contract to serial fixtures and explicitly enabled bounded concurrent inbound/submission services. Concurrent service workers share only the listener/TLS acceptor, open isolated SQLite/WAL connections, apply global concurrency plus socket-derived per-IP active/rate limits through expiring leases, and retain the same STARTTLS, timeouts, partial-read/pipelining, cross-tenant denial, strict AUTH, sender authorization, suppression, bounded MIME, SPF/DKIM/DMARC, mode-0600 evidence and transactional event contracts. `src/mime.kujo` parses bounded IMF/MIME metadata with root Date/From/Sender semantics, header/line/value/part/attachment/nesting/message limits, duplicate singleton rejection, explicit non-SMTPUTF8 header policy, strict multipart termination, safe filenames and body-free hashes. `src/feedback.kujo` normalizes bounded DSN recipient blocks and ARF complaints into versioned bounce/complaint models with deterministic classifications, privacy-hashed complaint recipients and evidence references. `src/dkim.kujo` implements bounded relaxed canonicalization, RSA-SHA256 signing and artifact verification without emitting private key material. `src/dkim_verify.kujo` verifies up to eight inbound RSA-SHA256 relaxed/relaxed signatures over streaming canonical hashes of the raw spool, performs bounded live or gated-fixture selector lookup, enforces From/header/key/tag policy and returns only normalized results/fingerprints. `src/main.kujo` supplies a SQLite/WAL-backed local control/queue CLI and loopback HTTP control plane, tenant-bound scoped credentials, idempotent acceptance, authenticated sender enforcement, pre-queue suppression, reputation/warmup snapshots, tenant-scoped IP-pool plan/apply/inspection/assignment and immutable message selection, queue-time Guard enforcement, one-click link/inbound evidence state, atomic lease claims, immutable attempt records, expired-lease recovery, immutable events and body-free tenant-scoped trace output.

`src/https_service.kujo` is the bounded native-TLS HTTP/1.1 transport for the canonical control-plane handlers in `src/main.kujo`. It accepts one request per connection, denies ambiguous framing, caps request lines, headers and bodies, and keeps large authorized uploads on the retained private-spool path. `parallel_map` supplies a fixed worker ceiling; each worker owns a SQLite/WAL connection, while unique expiring slots atomically enforce per-IP concurrency and minute limits. TLS is 1.2+, read/write/session deadlines are explicit, certificate/key files reload per connection, and durable plan/apply drain state stops new accepts without changing API models. A killed process leaves an expiring lease rather than silently clearing admission evidence.

`src/cluster.kujo` is the PostgreSQL multi-node coordination boundary. It reads a database URL and public CA bundle only from exact mode-0600 non-symlink files. Kujo core's reusable `db_connect_postgres_tls` connector forces TLS 1.2+, peer-chain verification and hostname verification even when the supplied URL requests plaintext; malformed trust, hostname mismatch, untrusted certificates and plaintext servers fail closed with secret-free errors. Ordinary `db_connect` is reachable only behind a double-gated loopback test profile. The cluster applies a transactionally locked schema migration, publishes monotonically versioned immutable control snapshots, registers heartbeat-bound active or draining nodes, and admits only active-version queue references. `src/control_snapshot.kujo` projects domains, scoped bcrypt credentials, send-limit policies, DKIM public identities, relay credential fingerprints and IP-pool definitions; `src/cluster_control_runtime.kujo` requires every production API, SMTP and scheduler node to prove the exact local projection against the active PostgreSQL digest. Missing identity, retired snapshots, local drift, revoked credentials, unauthorized domains, changed relay secrets and DKIM mismatches fail closed. DKIM private paths remain node-local, but each private key must be an owner-only regular file and pass a sign/verify challenge against the canonical public identity before use. Independent Kujo processes claim work with `FOR UPDATE SKIP LOCKED`; a worker can claim only its exact configuration version. Lease, execution and result changes persist immutable events transactionally. An expired pre-network lease defers safely, while an expired lease whose network boundary was recorded quarantines as ambiguous. Cluster HTTP and authenticated SMTP acceptance atomically commit payload-bound idempotency, shared suppression, exact quota reservation, submissions, recipients, submission-time IP-pool identity, queue rows and immutable events under the active configuration version and digest. `src/blob_store.kujo` and `src/s3_store.kujo` provide bounded tenant-partitioned filesystem and S3-compatible content-addressed backends; versioned manifests resolve message parts without placing bodies in PostgreSQL. Outbound workers validate the canonical manifest against the leased recipient, reject conflicting node-local projections before network work, atomically reserve shared Reputation Guard capacity before network work, record the network boundary, and commit normalized attempts and outcomes back to PostgreSQL. PostgreSQL schema v5 makes manifest, body and attachment ownership explicit through an immutable per-submission reference ledger. Admission and lifecycle operations share one advisory guard, so collection cannot race publication. Terminal references age out through deterministic exact-hash plans; zero-reference objects use durable `COLLECTION_PENDING` receipts so interrupted deletion reconciles safely. Content backup copies one locked, verified active-object inventory into a second tenant-partitioned CAS and restore revalidates every currently active object. PostgreSQL schema v6 makes destination/message-kind Reputation Guard snapshots, warmup ceilings, provider observations, immutable signals and guard decisions authoritative. A per-tenant/domain advisory lock serializes rate/concurrency reservation across nodes; fresh Google or Microsoft evidence can tighten but never relax policy. Two independent scheduler nodes pass a bounded 32-message guarded campaign through an authenticated STARTTLS relay fixture with zero duplicate attempts. PostgreSQL schema v7 makes service control generations, worker heartbeats and per-peer connection/rate leases authoritative across scheduler, webhook, SMTP and HTTPS nodes. Registration cannot overwrite `PAUSED` or `DRAINING`, mutations require the exact deterministic plan hash, and admission fails closed on authority or configuration loss. Schema v8 makes normalized DSN, ARF, unsubscribe, DMARC, TLS-RPT and provider feedback facts plus suppression and reputation effects authoritative in PostgreSQL; bounded raw artifacts use the shared CAS. Live external object-storage certification and production-scale multi-node capacity remain incomplete, so HA remains unclaimed.

`src/tls_report.kujo` bounds and normalizes RFC 8460 JSON observations with stable report/failure identities and raw-evidence references. The control plane enforces tenant-domain ownership and persists summaries/details transactionally while keeping raw input in a mode-0600 evidence file.

The MIME data path additionally uses Kujo core commit `dc251ac` to stream strict identity, Base64 and quoted-printable leaf decoding with fixed input memory and explicit output, line and prefix ceilings. `src/mime.kujo` consumes only a 32-byte ephemeral prefix for deterministic magic classification, validates ASCII/UTF-8 claims, and returns decoded hashes, classes, policy and reason codes without returning content. `src/mime_outbound.kujo` builds deterministic text/HTML alternatives and attachment parts from private blob ranges, emits Base64 in 76-column CRLF lines, safely percent-encodes UTF-8 attachment parameters and never materializes the complete wire in a language string. Malformed content is rejected before final SMTP acceptance; executable, archive, opaque, embedded, unsupported-charset and attachment content is retained only in the private quarantine path pending an external scanner.

`src/mta_sts.kujo` generates an exact bounded RFC 8461 policy and derives its DNS policy id from the policy bytes. Both HTTP profiles serve that policy only for the expected `mta-sts.<domain>` Host with explicit content type and cache lifetime. The HTTPS profile owns TLS termination and certificate reload; live public policy-fetch evidence remains incomplete.

`src/webhook.kujo` defines HTTPS/fixture destination policy, normalized event subscriptions, canonical HMAC-SHA256 payloads and bounded deterministic retry/dead-letter decisions. Active tenant hooks are matched transactionally when control-plane or inbound SMTP events are persisted. `src/webhook_service.kujo` selects deterministic due batches and starts at most 32 capability-restricted Kujo children; each child claims one durable delivery lease, reads the fingerprint-verified mode-0600 active key, adds an independently identified previous signature during bounded grace, sends a timestamped/idempotent body-free envelope through Kujo's DNS-pinned/no-redirect/private-denying HTTP primitive, then atomically records delivered, deferred or dead-letter evidence without retaining the response body. The parent persists health and bounded failure state and obeys plan/apply pause, resume and drain controls. If a child is killed after the destination observes the request, its lease expires and the same delivery identity/idempotency key is retried; this is deliberate at-least-once webhook delivery, not a false exactly-once claim. Independent tests prove simultaneous signed requests, dual-key verification and killed-child recovery. Public management coverage, sustained load and live public-destination evidence remain incomplete.

`src/artifact_lifecycle.kujo` owns the raw-content retention boundary. It scans only fixed private directories and strict filename classes, resolves every path to canonical database ownership, distinguishes active/fresh from terminal evidence, produces a content-free deterministic deletion plan and mutates only when the exact plan hash is supplied. Outbound blobs/MIME/wire, interrupted uploads, inbound SMTP, normalized feedback, DMARC/TLS reports and provider observations share this boundary; their normalized facts and immutable deletion receipts outlive raw content.

Internet delivery is disabled by default. Production readiness requires a fresh signed result from the external relay-probe trust boundary: the control plane issues a one-hour deterministic challenge bound to tenant/domain/host/port and a pinned public key; an independently deployed Kujo client runs nine no-`DATA` SMTP scenarios, signs exact canonical observations, and the control plane stores an immutable mode-0600 receipt valid for no more than 24 hours. Doctor and direct/relay workers recompute freshness and receipt existence, so stale or deleted evidence fails closed. The mechanism and independent fixture interoperate; a live public-listener receipt is still absent. The Kujo SMTP client performs a bounded command/reply exchange, requires an exact STARTTLS capability, verifies the certificate and hostname through Kujo TLS, reissues EHLO after upgrade, signs with the one active verified DKIM selector and streams a private immutable DATA artifact. Independent Python fixtures prove direct and authenticated-relay interoperability, downgrade refusal, safe pre-DATA relay fallback, credential secrecy, complete multipart parsing, attachment fidelity and BCC privacy; OpenSSL independently verifies the streamed DKIM signature and body hash. The inbound and submission services execute concurrent STARTTLS sessions through a bounded worker pool, enforce socket-derived per-IP admission and isolate database connections. DATA is framed line-by-line with the RFC line ceiling, dot-unstuffed, and written through a retained Kujo private-spool handle capped at 26.22 MB. Old unreferenced temporary or published spools are never silently deleted: `server spool-recover` produces a deterministic age/reference plan and explicit quarantine receipts. Service startup remains explicitly gated and reports `production_ready: false`; the ClamAV adapter is complete but real current-signature scanner deployment and live public evidence remain absent. DMARC policy discovery uses the RFC 9989 DNS Tree Walk rather than a Public Suffix List and consumes Kujo's stable NXDOMAIN/NODATA identity. The development HTTP server remains loopback-only; the new HTTPS profile exposes the same complete canonical request routes through bounded concurrent native TLS, strict framing, preflight upload authorization, per-IP admission, certificate reload and durable drain/resume. Capability evidence is local, so public deployment and policy-fetch evidence remain incomplete. Destination-aware supervised single-node scheduling and webhook dispatch are implemented. PostgreSQL coordination is tested separately; shared body storage and end-to-end multi-node service wiring remain incomplete. Their adapter boundaries are stable, but enterprise/production readiness is not claimed.

The historical scanner-deployment wording immediately above is superseded:
the ClamAV adapter and real current-signature local interoperability are
complete; Linux deployment-host supervision and live public evidence remain
open.

HTTP and authenticated SMTP submission now use canonical PostgreSQL acceptance
and shared CAS content. Outbound scheduler/delivery also uses canonical leases,
execution boundaries and result state. Immutable PostgreSQL snapshots now own
domain/credential/send-policy/DKIM/relay/IP-pool authority. Dynamic reputation
and warmup are PostgreSQL-authoritative under schema v6. Service control,
health and connection admission are PostgreSQL-authoritative under schema v7.
Feedback mutation is PostgreSQL-authoritative under schema v8. Production
object storage, global metadata retention and sustained-load
readiness remain incomplete.

The earlier scheduling-deferred statement is superseded by the implemented
service below and its PostgreSQL/shared-CAS multi-node fixture gates.

`src/scheduler.kujo` is the supervised outbound execution boundary. A bounded
parent uses Kujo process isolation to start at most 32 long-lived Kujo worker
processes; each worker handles a deterministic quota instead of paying a
process start per message. Workers recover expired leases, atomically claim due
messages, apply the most-specific destination and message-kind Reputation Guard
snapshot, and execute the canonical direct, relay, or direct-then-relay path.
The child runtime is always untrusted and receives only filesystem read/write,
environment read, network client, database, and clock capabilities. Private
destinations remain denied except behind a fixture-only escape that cannot be
combined with live delivery. Durable heartbeat/event rows expose generation,
processed count, restart count, state, last code and message identity without
content or credentials. A crashed or timed-out worker is restarted within a
bounded budget; already processed quota is preserved, and any `STARTED`
ambiguous SMTP execution is recovered to quarantine. Plan/apply control supports
pause, resume and drain. SQLite proves the local process-control model. The
PostgreSQL contract additionally proves shared-CAS materialization,
multi-process claims, independent scheduler-node delivery, draining, rolling
configuration compatibility and conservative recovery. PostgreSQL schema v7
supplies shared control-plane and service-control authority. Sustained-load,
deployment and failure-domain evidence remain required for production readiness.

Google Postmaster Tools v2 is now one implemented provider-adapter boundary.
The control plane stores only an owner-only token-file reference and fingerprint,
performs a bounded official-API query, privately preserves the raw response and
normalizes daily metrics into a versioned observation. The scheduler consults
only fresh Google observations for Google destinations. External data can
quarantine or lower a local ceiling but cannot override a stricter local state.
Yahoo CFL now requires Yahoo's published exact envelope/DKIM identity plus the
tenant report recipient and sending domain before canonical ARF ingestion.
Microsoft JMRP uses the same path but requires operator-pinned enrolled
identities because its public material does not publish stable reporter
origins. Microsoft SNDS operator exports normalize into fresh Microsoft-only
Guard input; the generated live access URL is mode-0600 and exact-origin
restricted, and undocumented response formats fail closed. Live enrollment
and interoperability evidence remain incomplete.

`src/spf.kujo` is the bounded recursive SPF evaluator. It consumes the same
canonical policy analyzer for syntax, then resolves live Kujo DNS or an explicit
offline fixture through one adapter contract. Global DNS, void, recursion, MX
fanout and trace limits travel with the evaluation state across include and
redirect recursion. Address authorization uses Kujo core A/AAAA lookups and the
family-aware `ip_cidr_contains` primitive added in core commit `7733dbb`.
Transport errors remain `temperror`; malformed policy, cycles and exceeded
limits remain `permerror`. The evaluator implements RFC 7208 macro transforms,
IPv6 nibble expansion, bounded forward-confirmed `%{p}`, PTR interoperability
and publisher `exp` text. SMTP supplies the actual envelope sender, most recent
HELO/EHLO, receiver identity and evaluation epoch. Publisher explanations are
ASCII/control-bounded diagnostic data and never override local policy.

IP-pool selection is connected to the socket boundary rather than remaining metadata. `ip-pool verify` records two separate facts: a capability-gated ephemeral local bind proof and Kujo's fail-closed IP-scope classification. Direct delivery actively repeats the bind probe before execution; live mode additionally requires a publicly routable classification. Outbound SMTP uses `tcp_connect_bound` to bind that exact source address before STARTTLS. Receipts expose only the non-secret pool/source identity, and fixtures prove complete signed delivery from a selected loopback pool while also proving loopback cannot pass the live public-source gate.

`src/routing.kujo` provides the immutable transport plan before delivery begins. It normalizes, deduplicates and preference/hostname-orders MX candidates, models implicit and null MX semantics, appends an authenticated relay only after direct candidates when policy permits, requires STARTTLS on every route and includes the selected source IP in the plan hash. Fallback is allowed only before remote acceptance can be ambiguous: connect/TLS failures may advance to another MX or relay, permanent replies terminate, and a lost response after message DATA is quarantined rather than retried. `route plan` exposes live read-only DNS observations or explicitly gated fixtures and never sends a message.

The SMTP transport has a separate relay-authentication entry point. It requires verified STARTTLS, requires the relay to advertise `AUTH LOGIN`, validates bounded credentials before connecting, authenticates before `MAIL FROM`, never includes credential values in its result, and preserves source-address binding. Tenant-bound relay configuration is durable and plan/apply controlled. Credentials remain in an owner-only, non-symlink JSON file; the database and all CLI/route outputs carry only an opaque credential reference. Independent fixtures prove the command sequence, reject unsafe credential files, and check that outputs and transcripts contain no credentials.

Direct-MX and authenticated-relay execution share the durable queue contract behind explicit plan/apply and `KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1`; separate loopback-only fixture gates cannot be combined with live mode. Both require a current lease, one active verified DKIM selector and an immutable `STARTED` execution before network I/O. Direct mode resolves and deterministically orders MX candidates, binds the verified pool address, requires verified STARTTLS and advances only on safe pre-DATA failures. An optional configured relay is attempted only after direct candidates are safely exhausted; permanent replies terminate and ambiguous DATA outcomes quarantine without fallback. Final execution outcome, all route observations, attempt, queue/message transition, trace event and hard-bounce suppression are persisted atomically. Interrupted `STARTED` executions are quarantined on lease recovery because remote acceptance may be unknowable. Independent direct and relay process-kill tests plus direct/fallback interoperability prove the conservative boundaries; live Internet evidence remains incomplete.

SQLite/WAL remains the complete single-node backend. The schema separates messages, queue state, delivery executions/attempts, events, suppressions, managed signing keys, send-limit policies/buckets/decisions, migrations and domains. Startup validates exact contiguous migration versions and names. Pending compatibility work runs once under `BEGIN IMMEDIATE`, stamps version 41 in the same transaction and rolls back as a unit; current-schema startup performs no application-table bootstrap. Two concurrent migrators serialize through a bounded 60-second busy window and recheck history after acquiring the lock. Submission uses the tracked Kujo `db_begin_immediate` primitive so concurrent workers atomically reserve abuse-policy capacity before queue insertion. One delivery worker atomically claims a due message with a bounded lease; only its lease owner can start and persist delivery. An expired lease with no network execution returns to `DEFERRED`; an expired lease with a recorded `STARTED` execution moves to `QUARANTINED` to prevent unsafe duplicate delivery. Both paths emit immutable reason-coded evidence. Terminal outbound content crosses a separate retention boundary: active queue references are retained, while eligible private blob/MIME/wire files require a deterministic bounded plan and exact-hash apply. Content-free receipt state reconciles a crash after unlink but before metadata completion; hashes, events and trace facts survive deletion. The PostgreSQL profile separately proves locked migration, concurrent `SKIP LOCKED` claiming, config-compatible rolling nodes, shared body materialization, two-node scheduler delivery and ambiguity-safe recovery. Immutable control snapshots are authoritative for domains, credentials, send policy, DKIM identity, relays and IP pools. Shared-CAS reference accounting, bounded collection and content backup/restore are PostgreSQL-coordinated across filesystem and S3-compatible backends. Dynamic Reputation Guard and warmup metadata are PostgreSQL-authoritative under schema v6. Service controls, worker health and per-peer connection/rate admission are PostgreSQL-authoritative under schema v7. Feedback mutation is PostgreSQL-authoritative under schema v8. The S3-compatible adapter is implemented, and a bounded 32-message/two-node scheduler campaign passes with zero duplicate attempts. Live external-store certification, full production PostgreSQL disaster-recovery drills and production-scale multi-node capacity remain deferred, so this is not yet a production multi-node deployment.

The object-adapter blocker in the preceding implementation history is now
closed at the offline contract level. The CAS backend may be an owner-private
shared filesystem or the Kujo-native S3-compatible adapter. S3 object keys are
tenant-hashed and content-addressed; streaming SigV4 PUT/GET/DELETE, remote
readiness, bounded paginated inventory, orphan recovery and cross-backend
backup/restore preserve the same opaque reference contract. Live external-S3
certification and production-scale multi-node capacity remain deferred.

PostgreSQL now owns acceptance metadata, shared quota/suppression decisions,
queue leases, execution/attempt results and trace projections for HTTP, SMTP
submission and outbound delivery. Canonical domain/credential/send-policy/
DKIM/relay/IP-pool authority is the active immutable PostgreSQL control
snapshot. PostgreSQL schema v5 coordinates shared-object references,
grace-bounded orphan recovery, collection and verified content backup/restore.
Dynamic reputation and warmup authority use PostgreSQL schema v6. Shared
service authority uses PostgreSQL schema v7, and feedback mutation uses schema
v8. The earlier full-database-recovery limitation is superseded by the
identity-bound encrypted PostgreSQL backup/restore contract, exact verification
and process-kill reconciliation. Live external-storage certification,
production restore drills and production-scale multi-node capacity remain deferred.

### Malware-scanner boundary

The older external-scanner wording is superseded by `src/malware.kujo`.
Scanner-marked MIME is streamed as the complete private raw message to a
loopback-only ClamAV `clamd` process using bounded `zINSTREAM` frames. Email
validates the mode-0600 path, size, hash and symlink state before connecting,
caps frames at 64 KiB and the reply at 4 KiB, normalizes only
clean/detected/error outcomes, and fails every transport or protocol error
closed to quarantine. A clean verdict removes only scanner-required policy;
executable, content-mismatch, charset, embedded-message and other independent
quarantine reasons remain authoritative. Events contain neither path nor body.
ClamAV remains an externally supervised, replaceable process.

### Deployment-supervisor boundary

`deploy/systemd/` maps the four long-lived single-node processes onto separate
least-privilege units. Systemd owns process restart and privileged port bind;
Kujo Email remains authoritative for durable pause/resume/drain state, leases,
queue recovery and readiness. `ExecStop` calls a bounded helper that applies a
reason-coded drain and waits for the main process, avoiding an immediate signal
that would bypass application leases. The secret-free deployment manifest is
machine-readable. This preserves a later container/orchestrator adapter without
changing service identifiers or control contracts.
## DNS provider boundary

`src/dns_provider.kujo` owns canonical desired/current normalization and the
provider-independent change model. The control plane supplies tenant/domain,
the selected DKIM public value and optional host addresses; providers supply
bounded observations. Only the Cloudflare adapter translates approved changes
to HTTPS requests. PTR remains outside this boundary as infrastructure-provider
state. Migration 34 adds durable pre-mutation DNS receipts so a killed or
ambiguous apply cannot be silently replayed. This supersedes the earlier
version-33-only storage description below.
