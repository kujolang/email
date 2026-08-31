# Kujo Email v1 implementation report

## Executive verdict

An evidence-backed Kujo-native foundation was built and pushed to `kujolang/email`. It is deliberately local-only and **not production-ready**. The full mandate remains the target contract; difficult unimplemented protocol/security work is explicit rather than silently deferred.

## What was built

- PackWrite execution package preserving R01–R76 and six bounded phases.
- Loop Engineering configuration and three recorded iterations.
- Deterministic Kujo core for message policy, versioned inbound/submission SMTP state and relay denial, retry jitter, provider grouping, DNS desired/live verification state, immutable direct/relay route plans, implicit/null MX semantics, ambiguous-acceptance quarantine, TLS host readiness, suppression decisions, Reputation Guard transitions and Doctor readiness.
- SQLite/WAL local state for domains, idempotent messages, queue entries, immutable delivery attempts, suppressions, scoped API credentials, schema migrations and immutable sequenced events.
- Agent-first JSON CLI plus a loopback HTTP API for scoped submission, tenant-scoped trace and suppression checks.
- OpenAPI 3.1, JSON Schemas, MCP scope manifest, Spec and Eval contracts.
- Dated primary-source provider matrix, RFC matrix, threat/abuse model, capability-gap report, architecture, data model, operations, migration, performance, dependency, Triple-Win, traceability and readiness documents.
- Muzzle, Fence and no-network Workcell verification configuration.

## Architecture and repositories

`kujolang/email`, `kujolang/kujo` and `kujolang/workcell` changed. Kujo core commits `5d9fdc2`, `32df023`, `7e3cd9d`, `bd1fdd0`, `d8882b2`, `f0b7c6a` and `389b554` add reusable capability-gated DNS, verified TLS/STARTTLS, bounded inbound HTTP handling, deterministic TCP peer/timeout/source-binding controls, fail-closed IP-scope classification and structured ephemeral bind probing with stable envelopes, certificate fingerprints, strict key permissions, bounded I/O and boundary/round-trip/security tests. Workcell commits `6ec2c9d` and `0f8a806` canonicalize existing host workspace mounts and document macOS shared-temp requirements discovered while isolating hostile Email fixtures. Control-plane tables and data-plane policy share canonical event/reason contracts. Live transport remains disabled by default and cannot pass the fail-closed open-relay readiness gate yet.

## Kujo and external components

Core implementation is Kujo (`src/*.kujo`). Bash is limited to launch/test/evidence wrappers. SQLite is accessed through Kujo builtins. No MTA is embedded. External provider/DNS/relay/feedback/malware components are only documented future adapters.

## Surfaces

CLI, authenticated loopback HTTP API, fixture-gated serial loopback STARTTLS inbound and authenticated SMTP submission listeners and schemas are implemented for the local foundation. The submission listener interoperates with PLAIN/LOGIN clients over TLS, reuses scoped credentials, enforces tenant sender identity and suppression, and queues bounded one-recipient transactional text messages. OpenAPI and MCP contracts are present. A canonical Kujo SDK plus maintained zero-dependency Python and TypeScript clients share the v1 submission/trace contract and pass 41 checks, including a real Kujo VM loopback call. Public concurrent SMTP/HTTPS operation, complete SMTP submission shapes, generated client packaging and a running MCP server are incomplete.

Canonical diagnostics remain `kujo doctor email`; project-local `kujo-email doctor` currently exercises the same readiness model pending Kujo Doctor framework integration.

## Doctor, reputation and suppression

Doctor emits explicit states and blocks production on TLS/DNS/DKIM/readiness. Email now exposes live `dns verify` and implicit-TLS `host check` commands backed by Kujo core; the canonical Doctor framework still needs to orchestrate these and the remaining network/authentication checks.

Reputation Guard now normalizes acceptance/complaint/bounce/deferral/velocity inputs, preserves freshness, emits all deterministic reason codes, applies NEW/WARMING/WATCH/THROTTLED/DEGRADED/QUARANTINED rate and concurrency ceilings, requires manual quarantine release, and recovers conservatively only after healthy windows. Warmup advances at most twofold under stricter health thresholds and regresses immediately. CLI plan/apply persists immutable reputation snapshots, warmup state, and tenant-scoped IP pools with validated addresses and deterministic domain/kind/criticality/priority assignment. Message acceptance records the selected pool and immutable route event; queue leasing enforces quarantine, hourly rate, concurrency and warmup ceilings with stable deferral evidence. `ip-pool verify` now records separate active local-bind and public-routability facts, and direct delivery repeats the bind proof immediately before execution. The selected active address is bound to the actual outbound TCP socket and independently observed in signed SMTP fixtures. Destination-specific persisted counters and provider APIs remain incomplete.

Suppression is enforced before queue insertion. Hard-bounce feedback creates a suppression; a second send is rejected with stable evidence. Complaint and unsubscribe paths create scoped suppression. Marketing/subscription acceptance now automatically derives a recipient/message-bound HMAC capability URL, generated RFC 8058 headers and a human-readable body URL are DKIM-signed and independently observed on SMTP wire, and the exact bounded POST creates immediate idempotent suppression plus trace events without returning recipient data. Public HTTPS deployment and managed unsubscribe-key rotation remain incomplete. HTTP suppression checks are tenant-scoped. Removal requires the dedicated `email:suppression:remove` scope and a bounded audit reason, denies ordinary send credentials, atomically records immutable actor/action/target/reason evidence and is non-mutating on replay.

Bounded DSN and ARF reports can now be ingested from files into normalized immutable Bounce and Complaint rows. Ingestion derives evidence identity from the report hash, binds the report message and recipient (or recipient hash) to a tenant-owned accepted message before mutation, applies suppression and queue/message state in one transaction, emits immutable events, and is idempotent on replay. Complaint machine output and listings retain only the recipient hash. Authenticated provider/webhook ingestion remains incomplete.

Bounded RFC 8460 JSON reports can also be normalized into immutable TLS report summaries and failure details. Twenty parser checks and 19 persistence checks cover stable identities, identity-conflict rejection, forward-compatible result types, tenant-domain binding, idempotency and mode-0600 raw evidence. This is a local file ingestion path, not yet an authenticated public endpoint or automated Reputation Guard input.

DMARC aggregate XML reports now have a Kujo-native bounded parser and immutable tenant-bound persistence path. Twenty-three parser checks and 15 integration checks cover deterministic identities and summaries, DKIM/SPF/disposition metrics, IP normalization, record/date/count/policy/auth-result bounds, duplicate fields, DTD/entity/comment/processing-instruction denial, idempotency, domain isolation and mode-0600 raw evidence. Normal CLI output contains summaries and evidence references, never raw XML. Compressed-report extraction, authenticated mailbox/provider ingestion and automated Reputation Guard input remain incomplete.

## Inbound, delivery and scale

SMTP sequencing, sender identity and relay authorization are explicit deterministic logic across inbound and submission modes. The state contract enforces command/recipient/DATA/MAIL-parameter bounds, STARTTLS/AUTH ordering, post-upgrade reset and local-domain-only unauthenticated delivery; 30 state checks and a separate nine-scenario open-relay matrix pass. Fixture-gated serial loopback listeners connect this contract to real TCP/STARTTLS, peer metadata and explicit timeouts. The inbound profile persists mode-0600 raw evidence plus body-free MIME metadata/events and passes 23 independent `smtplib` checks including external-relay and cross-tenant transaction rejection. The submission profile strictly handles AUTH PLAIN/LOGIN over TLS, scoped/expired/revoked bcrypt credentials, tenant sender authorization, suppression-first queueing and secret-free receipts; it passes 32 independent interoperability/security checks and accepts only one-recipient transactional `text/plain` messages. These profiles are not public or concurrent; DATA remains bounded in memory and no inbound authentication/content stages precede fixture acceptance. The Kujo MIME parser has 19 deterministic/adversarial checks covering multipart structure, folded and flooded headers, nesting/part limits, duplicate security headers, unsupported encodings and unsafe filenames while returning body-free hashes. DSN/ARF normalization has 23 checks for multi-recipient classification, enhanced statuses, required/duplicate fields, privacy hashing and IPv4/IPv6 validation. SPF/DMARC policy analysis has 33 checks covering record conflicts, syntax, mechanisms, address/CIDR bounds, DNS lookup ceilings, unresolved recursion, tag duplication, policy bounds and strict/relaxed alignment. A bounded Kujo SMTP client is independently tested over verified STARTTLS, refuses capability downgrade and binds the source address selected by an active IP pool. Its separate relay entry point requires verified STARTTLS plus advertised AUTH LOGIN, authenticates before `MAIL FROM`, preserves source binding and omits credentials from results. Tenant-bound relay configuration is durable and plan/apply controlled. It requires an exact owner-only, non-symlink credential JSON file and exposes only opaque references. Immutable route plans normalize and deterministically order MX targets, implement implicit and null MX behavior, consume configured relay references, and forbid retry after ambiguous DATA completion. Direct-MX and authenticated-relay execution are connected to leased queue state behind a disabled-by-default live gate. They record `STARTED` before network I/O, atomically persist outcome/attempt/queue/trace/suppression state, and quarantine ambiguous DATA or interrupted execution instead of retrying. Direct delivery advances among MX candidates only on safe pre-DATA failures and can use an explicitly configured authenticated relay only after direct exhaustion; permanent replies never fall back. Seventy-three interoperability checks cover direct delivery, public-source denial, source-bind revalidation and credential-secret-free direct-to-relay fallback; fifteen independent direct/relay process-kill checks pass. Kujo-native relaxed DKIM canonicalization and RSA-SHA256 signing pass internal and independent OpenSSL verification. Selector rotation enforces mode-0600 private files, exact DNS publication verification, activation/grace ordering and audited retirement; delivery refuses a missing/ambiguous active selector and the independent SMTP fixture observes the DKIM header on wire. Durable signed webhook routing is implemented for local operator-driven workers: tenant events enqueue idempotent deliveries; mode-0600 secrets produce canonical HMAC payloads; leases, deterministic retries and dead-letter state persist; DNS pinning, no redirects, private-destination denial and a 64 KiB response ceiling close the tested SSRF paths. A supervised concurrent dispatcher, public management API, key rotation and crash/load proof remain incomplete. Production concurrent listeners, complete submission/MIME shapes, streaming DATA/content scanning, destination-aware supervised scheduling, authenticated feedback ingestion and compressed DMARC extraction, recursive SPF/live authentication, Public Suffix List-backed DMARC discovery, DKIM inbound verification/live lifecycle proof, live delivery evidence and malware adapters are incomplete. Production readiness remains denied.

SQLite/WAL and transactional submission are implemented. Atomic single-node worker leases, result application, immutable execution/attempt evidence, expired-lease logical recovery and real process-kill quarantine for direct and relay delivery are tested. Interrupted executions and ambiguous DATA outcomes fail closed to quarantine. Blob retention, a complete migration runner, PostgreSQL/multi-node coordination, HA and rolling upgrades are incomplete and unclaimed.

## Standards and providers

RFC/provider status is in `docs/RFC_MATRIX.md` and `docs/PROVIDER_REQUIREMENTS_2026-08-31.md`. Only partial behaviors backed by tests are marked partial. No full RFC compliance claim is made.

## Security, fuzz and performance

Threat/abuse models, relay-negative logic, fail-closed policy, hashed/tenant-bound/revocable scoped credentials, bounded HTTP requests, sender-domain enforcement, disabled-by-default live transport, security limits and an isolated no-network Workcell policy-fixture test exist. Webhook SSRF, DNS-rebinding mitigation, redirect refusal, signature/replay, bounded-response, retry and inbound-route fixtures pass. Direct and relay worker process-kill recovery passes; broader inbound crash campaigns, full fuzzing, broader hostile MIME/parser tests, broad cross-tenant authorization and load benchmarks are incomplete. No performance number or enterprise scale claim is made.

## Verification

- PackWrite: valid, zero warnings.
- Spec: strict valid, zero warnings.
- Kujo checks: pass.
- Deterministic core: 17 assertions pass.
- SMTP wire contracts: 21 assertions pass.
- Inbound SMTP state/security: 28 state/boundary assertions and 9 open-relay negative scenarios pass.
- Inbound SMTP interoperability: 23 independent-client checks cover TCP/STARTTLS, MAIL SIZE/BODY, actual relay/cross-tenant denial, local acceptance, peer metadata, private raw evidence and body-free inspection.
- MIME parser: 19 deterministic and hostile-structure assertions pass.
- MIME interoperability: 16 checks match Python's standard-library parser for media type, part and attachment counts across plain, alternative and attachment fixtures; unsafe filename policy is independently contrasted.
- Feedback normalization: 23 DSN/ARF assertions pass.
- SMTP interoperability/security: 73 loopback checks pass, including verified TLS 1.3, post-upgrade EHLO, signed-wire DKIM, independently observed one-click headers, downgrade refusal, durable direct delivery and safe authenticated-relay fallback.
- DKIM: 16 Kujo assertions, 3 independent cryptographic checks and lifecycle integration checks pass, including the RFC relaxed empty-body vector, OpenSSL verification and mode-0600 key rotation ordering.
- Reputation Guard/warmup/IP pools: 31 deterministic checks cover signal thresholds, multi-reason metrics, ceilings, manual quarantine, conservative recovery, observed-health warmup, address validation, pool isolation and scheduler guard denials.
- Integration: 91 checks pass, including normalized DSN/ARF transactional ingestion/replay/privacy/binding/suppression, reputation/warmup and conflict-safe IP-pool plan/apply/selection evidence, scheduler quarantine enforcement, credential plan/apply/private-file/revocation, idempotency, atomic lease ownership, bounded retry deferral, delivery-result persistence and lease-expiry recovery.
- One-click unsubscribe: 24 unit checks and the API/SMTP integration paths cover HTTPS/origin gating, token privacy/binding, exact POST validation, automatic headers, immediate suppression, replay and trace evidence.
- HTTP API integration: 35 checks pass, including authentication, scopes, tenant-bound trace, idempotent submission, automatic one-click unsubscribe, unknown-field/content-type rejection, secret revocation and 8 MiB body rejection.
- Eval: 49/49 expanded foundation gates pass, including Reputation Guard/warmup/IP-pool source verification, DSN/ARF/DMARC aggregate normalization, SPF/DMARC policy analysis, one-click unsubscribe, inbound SMTP and durable direct/relay execution.
- Fence: 0 violations.
- Muzzle: final verification success with preserved local log/report.
- Workcell: no-network hostile SMTP/MIME run `wc-21f3915ee14545d28b06f94c5d57e127` passed 6 policy checks, 9 open-relay negatives and 19 MIME adversarial checks; its five-file manifest verified offline.
- Loop Engineering: product gates passed, but the harness reached `blocked` after its generated evidence contained trailing whitespace and the diff gate failed three times; those evidence files were normalized afterward. The earlier recorded SSH blocker is resolved and the repository is pushed.

## Known limitations and deferred items

All production-critical limitations are listed in `docs/PRODUCTION_READINESS.md` and mapped in `docs/TRACEABILITY.md`. Reusable Kujo TLS/STARTTLS/certificate, DNS, TCP peer/timeout/source-binding, IP classification/bind probing and bounded HTTP primitives plus the first durable queue, direct/relay execution, DKIM signing/lifecycle, scoped API/SDK clients, static SPF/DMARC, one-click and loopback inbound-listener slices are resolved. The most important remaining blockers are public concurrent SMTP/submission and supervised scheduling, an independent open-relay readiness promotion check, DKIM inbound/live lifecycle proof, recursive SPF/live authentication, PSL-backed DMARC discovery and content/report parsing, broader process-kill/ambiguous-outbound recovery, provider integrations, fuzz/load/live evidence, public concurrent HTTPS and SDK packaging.

## Evidence index

See `evidence/INDEX.md`, `.loop-engineering/`, `.eval-results/` (local generated), Muzzle reports (local generated), Workcell receipts (local generated), and RunLedger run `2026-08-31-codex-kujo-email-v1-foundation-001`.
