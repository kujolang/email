# Kujo Email v1 — Agentic-First, AI-Native Email Infrastructure Primitive

This file is the execution mandate for the `kujolang/email` implementation. The original user mandate is authoritative. Requirement identifiers below preserve its complete scope and are used for traceability from requirement to work item, implementation, test/Eval, and evidence. A requirement may be marked `implemented`, `partial`, `deferred`, or `blocked`; no unverified feature may be described as complete.

## Mission and role

Build an official, production-oriented, self-hosted email infrastructure primitive in Kujo: initially suitable for one legitimate sending domain and architecturally stable for multi-domain, multi-tenant, high-volume operation. It must provision and verify domains, submit via HTTP and SMTP, receive SMTP, parse and route inbound mail, deliver direct-to-MX or by explicit smart relay, process bounces and complaints, suppress recipients, manage reputation/warmup/IP pools, trace every message, and expose safe operations to humans and agents.

Implementation is Kujo-first. Rust is allowed only for the smallest reusable generic runtime primitive that Kujo cannot safely express. External MTAs are interoperability or optional adapters, never the production core. Every production-ready claim requires evidence.

## R01–R06: governing principles and workflow

- R01 Agentic first: every meaningful capability must have stable CLI, HTTP API, canonical Kujo SDK, generated TypeScript/Python SDK where practical, MCP/tool surface where useful, versioned JSON/JSONL/events/schemas, deterministic plans and receipts. No UI-only operation and no prose scraping.
- R02 AI-native, not AI-dependent: deterministic code must parse SMTP, validate SPF/DKIM/DMARC, enforce suppression/relay/auth, sign messages, schedule retries, and gate production. Optional AI can explain or suggest classifications but cannot override authoritative rules.
- R03 Determinism: normalize config, policy, serialization where standards allow, DKIM canonicalization, routing, suppression, queue transitions, retry/jitter, reputation inputs, provider grouping, diagnostics, DNS/config generation, CLI envelopes, SDK shapes, errors, and evidence. Derive bounded jitter from stable IDs. Capture external nondeterminism as observations.
- R04 Fail closed: block open relays, missing DKIM for direct production send, forward/reverse mismatch, bad TLS, malformed policy, unknown tenant, bad credentials, suppressed recipients, missing marketing unsubscribe metadata, unsafe webhooks, oversized messages, and secret-exposure risks.
- R05 Maintain a stricter internal baseline than provider minimums for SPF, DKIM, DMARC/alignment, FCrDNS, TLS, MTA-STS, TLS-RPT, one-click unsubscribe, bounce/complaint/suppression, abuse controls, reputation, and auditability. Provider requirements are dated/versioned data.
- R06 Production/enterprise posture requires crash recovery, durable queues, bounds/backpressure, concurrency/throttling, isolation, IP pools, multi-node path, telemetry, audited config, credential/DKIM rotation, DR, migrations/upgrades, load tests, fuzzing, and security tests. Record a Triple-Win entry for each substantial feature: operator/developer, agent/automation, ecosystem/recipient.

## R07–R10: repository, capability gaps, architecture, integration

- R07 Inspect current `kujolang/kujo` source, docs, tests and release state before coding. Verify raw TCP, bytes, crypto, schema/JSON, secrets/private files, HTTP client/server, database, capabilities, Doctor profiles/namespaces, and external subcommand conventions. Independently verify TLS socket, STARTTLS, certificate inspection, DNS MX/TXT/PTR/TLSA/DNSSEC, programmable HTTP server, streaming body, connection bound, timeouts, and raw-byte framing capabilities.
- R08 Use PackWrite first to compile this mandate into its canonical `agent/` package with mission, scope/non-goals, architecture, product/agent contracts, RFC/provider matrices, capability-gap report, security/abuse models, data model, API/CLI/SDK/MCP contracts, work breakdown, dependency decisions, Eval/load/migration/operations plans, acceptance criteria, traceability matrix, and evidence index.
- R09 Execute implementation using the installed Loop Engineering harness in bounded Goal→Context→Act→Evaluate→Record→Stop loops with explicit contracts, red-team pressure, evidence, gates, and honest blocker classification.
- R10 Use Kujo ecosystem tooling where material: Spec for executable contracts; Eval continuously; RunLedger for build/operational receipts; Muzzle for quiet log-preserving runs; Watchdog for telemetry; Workcell for hostile/fuzz/external-MTA isolation; Fence/Leash/capabilities for policy; Dispatch for resumable workflows; CaseFile/Scent when they strengthen evidence/provenance.

## R11: Kujo Capability Gap Protocol

For every missing capability stop that slice, create a minimal Kujo reproducer, verify absence in source/docs/tests, record the gap and classify it as generic runtime, Email-specific, OS/infrastructure, or third-party service. Prefer adding a generic runtime primitive to `kujolang/kujo` with capability gates, bounds, deterministic errors, VM/interpreter parity, docs, tests, and release/CLI contract updates. Resume Email on that primitive. Isolate unavoidable external dependencies behind narrow documented adapters with security, licensing, operations, and replacement path. Do not move major Email logic into Rust. Investigate TLS client/server/STARTTLS/cert inspection, DNS MX/TXT/PTR/TLSA/DNSSEC, HTTP server/streaming/bounds/timeouts, and binary framing early.

## R12–R16: product boundary and machine surfaces

- R12 V1 is a self-hosted ESP/delivery and inbound-processing primitive, not webmail or Google Workspace. Support direct MX, relay, SMTP/HTTP submission, inbound SMTP/parse/webhooks, domain/DNS/authentication, queue/retry, bounce/complaint/suppression/unsubscribe, classification, routing, reputation/warmup/IP pools, trace/events/metrics, multi-domain/tenant architecture, and CLI/API/SDK/MCP. IMAP/JMAP is future-only.
- R13 Use control-plane/data-plane separation. Control plane owns tenants, domains, credentials, DNS, policies, routes, pools, suppression, reputation, events, webhooks, keys, config, and agent contracts. Data plane owns HTTP/SMTP/inbound entry, validation, policy, suppression gate, durable queue, reputation guard, scheduler, outbound SMTP. Require explicit domains, stable internal events, adapters, no hidden mutable global state, versioned config, deterministic migrations, safe workers/leases, idempotency, and immutable submission identity.
- R14 Preferred repository is `kujolang/email`, Kujo source canonical, with only generic runtime improvements in `kujolang/kujo`. Expose external `kujo-email` as `kujo email` if ecosystem conventions support it. Extend canonical Doctor only as `kujo doctor email`, `--json`, `--deep`; never add competing `kujo email doctor`.
- R15 Agent-first CLI capabilities: init/inspect/status; domain add/list/show/verify/remove; DNS plan/apply/verify/diff; host check/inspect; send/submit/receive-test; trace/events; queue status/list/retry/cancel/pause/resume; suppression check/add/remove/list/import/export; reputation overall/domain/IP/destination; warmup status/start/pause/resume; IP-pool list/create/inspect/assign; route list/add/test; key list/rotate/verify; webhook list/add/test; server start/status/stop. Refine names cohesively but preserve capabilities. State changes use JSON, dry-run/plan/apply as appropriate, idempotency, stable exit codes, deterministic ordering, and versioned schemas.
- R16 `kujo doctor email` is read-only by default; deep checks never silently send production mail, mutate infrastructure, rotate keys, alter queues, or call paid services. Emit states NOT_CONFIGURED, DNS_PENDING, NETWORK_BLOCKED, AUTH_INCOMPLETE, SECURITY_FAILED, REPUTATION_RISK, WARMING, READY, DEGRADED, QUARANTINED with stable reason codes.

Doctor coverage: public/static IP, inbound/outbound 25, 465/587, PTR/FCrDNS, EHLO identity, cert/TLS policy, clock, permissions, queue/DB/disk/resources; MX/SPF syntax+lookup count, DKIM selector/key/public match/signing, DMARC/alignment/reporting, MTA-STS, TLS-RPT, CAA, optional DANE/DNSSEC, invalid SMTP proxying; dated Gmail/Microsoft/Yahoo/Apple requirements, approved Spamhaus/reputation feeds, domain/return-path alignment; open-relay negative tests, AUTH/TLS, limits, suppression/complaint/bounce/unsubscribe, webhook SSRF, admin gates; API/OpenAPI/MCP/CLI schema and scoped-token readiness with no secrets.

## R17–R21: typed submission, API, SDK, MCP, schemas

- R17 First-class message kinds: transactional, notification, subscription, marketing, and consider security/critical_transactional. Policy controls consent/list membership, suppression, one-click/human unsubscribe, bulk/list headers, warmup, pool, and limits. Use Kujo enums/validated structs/schema with deterministic parsing.
- R18 Versioned HTTP send API: idempotency key, tenant/project, kind, From/To/CC/BCC/Reply-To, subject, text/HTML, governed headers, attachment references, tags/metadata, optional schedule, authorized route/pool override. SMTP submission is standards-compliant, authenticated, and separately authorized from relay.
- R19 Canonical Kujo SDK is mandatory with ergonomic typed builder/send surface. Reproducibly generate and contract-test TypeScript and Python clients if practical; optional Rust client only if low-cost.
- R20 Constrained MCP surface maps to canonical models: send, message get/trace, domain list/health, reputation, queue, suppression check/add, events, DNS plan, Doctor. Scope dangerous operations independently, including transactional vs marketing send, own-message read, DNS write, key rotate, unsuppress, tenant admin.
- R21 Produce OpenAPI 3.1, JSON/config/event/CLI/MCP schemas, stable error codes, request/message/tenant/trace/idempotency identifiers, pagination/cursors, explicit UTC timestamps/schema versions, deterministic key ordering, SSE/NDJSON streaming. Never expose secrets in errors.

## R22–R26: SMTP, TLS, DNS, host, routing

- R22 Standards-grounded explicit SMTP state machine based on current primary specs: SMTP, IMF, submission, AUTH, enhanced codes, DSN, STARTTLS/implicit TLS, MIME, PIPELINING, 8BITMIME, limits, and SMTPUTF8 when supported. Parser must stream with line/command/message/timeout/resource bounds, deterministic state errors, partial IO handling, safe pipelining, and fuzz coverage.
- R23 TLS is first-class: STARTTLS, implicit submission TLS, certificate/hostname validation, reload/rotation, modern versions/ciphers, SNI, safe randomness/keygen. Implement reusable Kujo TLS primitives when absent. Test downgrade and misconfiguration.
- R24 Canonical DNS desired state models host/sending/envelope/receiving/bounce/DMARC/MTA-STS/TLS-RPT/DKIM relationships and A/AAAA/MX/PTR expectations/SPF/DKIM/DMARC/MTA-STS/TLS-RPT/CAA/optional TLSA. Workflow is observe + desired → deterministic plan/diff → explicit apply via adapter/manual bundle → propagation verify → Doctor. Cloudflare and provider-neutral manual plan are minimum; evaluate Route53. Model PTR separately. Never mutate invisibly.
- R25 Host suitability checks: stable public IP, outbound/inbound 25, submission ports, PTR capability/status, hostname, detectable provider restrictions/blocked symptoms, IPv4/IPv6, cert prerequisites. One TCP connect is not a provider-support claim.
- R26 Support direct and relay modes plus controlled auditable fallback without duplicate delivery. Relay transport never bypasses policy/suppression/events/trace. Model at-least-once reality honestly; idempotent submission and durable state minimize duplicates.

## R27–R31: queue, retry, reputation, warmup, feedback

- R27 Crash-safe durable queue with states ACCEPTED, VALIDATED, POLICY_PASSED, QUEUED, SENDING, DELIVERED/REMOTE_ACCEPTED, DEFERRED, BOUNCED, SUPPRESSED, QUARANTINED, CANCELLED, EXPIRED; atomic transitions, leases/expiry/recovery, destination grouping, rate/concurrency/backpressure, cancellation/DLQ, disk/retention bounds. Distinguish remote SMTP acceptance from inbox placement. Provide SQLite/WAL single-node and stable storage interface for PostgreSQL multi-node/object blobs without gratuitous infra.
- R28 Deterministic retry classification uses reply class, enhanced status, provider, attempts, age, policy. 4xx generally defer, 5xx generally terminate with versioned exceptions. Bounded schedule and stable-ID jitter; trace every decision.
- R29 Reputation Guard is explicit and explainable across domain, DKIM selector, envelope domain, IP, pool, tenant, destination group, and kind. Normalize accepts, deferrals/failures, status codes, bounce/complaint/unsubscribe, auth/TLS, blocklists/provider reputation, velocity/change, warmup. States NEW/WARMING/HEALTHY/WATCH/THROTTLED/DEGRADED/QUARANTINED. It reduces destination rate/concurrency and recovers conservatively with stable reason codes.
- R30 Warmup controller uses age, success, bounce/complaint/deferral, destination response, volume consistency, provider data, and conservative ceilings; observed health gates advancement. Explain current ceiling and next criteria.
- R31 Official provider-feedback integrations where supported: Google Postmaster API, Yahoo CFL, Microsoft SNDS/JMRP and stable equivalents. No dashboard scraping. Isolate credentials, preserve normalized and raw evidence refs, record freshness, degrade gracefully, never block SMTP because a dashboard API is down.

## R32–R38: complaints, suppression, unsubscribe, authentication policy

- R32 Normalize ARF/feedback complaints with complaint ID, source/time, original message ID, privacy-policy recipient representation, domains/IP/provider/type/raw evidence/tenant/suppression action. Minimize sensitive content; feed suppression and Reputation Guard.
- R33 Strong suppression primitive with reasons hard bounce, repeated soft policy, complaint, unsubscribe, admin, legal, abuse; scopes global/tenant/domain/list/recipient. Gate before queue; return stable reason/evidence. Removal is privileged with audit reason. Import/export is normalized/deduplicated.
- R34 Marketing/subscription policy automatically creates current one-click and human unsubscribe semantics and hosts an authenticated/idempotent HTTPS POST endpoint. Immediately suppress/update list, emit event, affect reputation. Tracking pixels/link rewriting default off.
- R35 SPF desired-state generation and Doctor verification for syntax, authorized IPs/relays, lookup limit, alignment, conflicts. Never blindly flatten/rewrite third-party SPF; plan exact changes.
- R36 DKIM mandatory for direct production: secure keygen/private permissions, selectors, canonicalization/signing, independent verification, DNS verification, safe overlap rotation/rollback/audit. Default compatible secure key profile; replacement must be proven before retirement. Treat Ed25519/dual signing conservatively.
- R37 DMARC generation/validation/alignment/report ingest/policy guidance. Never aggressively reject an apex without inventorying legitimate senders; stricter dedicated subdomain policy may be safer. Report SPF/DKIM alignment, p/sp/reporting/external authorization. Normalize aggregates into diagnostics/reputation.
- R38 Automate MTA-STS TXT+HTTPS policy/version/certs and TLS-RPT TXT+report ingest. Optional DANE/TLSA requires DNSSEC, rotation integration, and stale-record Doctor gate.

## R39–R44: hostile inbound, relay safety, MIME, webhook, bounce, pools

- R39 Treat inbound as hostile. Bounded pipeline: connection policy → protocol limits → sender/IP signals → SPF/DKIM/DMARC/optional ARC → size/header → bounded MIME → malware/spam adapter or quarantine → route. Defend malformed sessions, floods/slowloris, huge/deep/recursive/decompression inputs, malicious HTML/attachments/URLs/Unicode, crypto exhaustion, parser/regex DoS, enumeration, brute force, webhook/SSRF.
- R40 Open-relay prevention is existential: explicit automated unauthenticated relay variants; readiness/release fails on any success. AUTH and relay authorization are separate; no implicit internal trust without explicit network policy.
- R41 Bounded MIME: streaming where possible; limits for header bytes/count, nesting, attachments, part/expanded totals; charset safety, filename normalization/path traversal rejection, content types, raw preservation, deterministic errors. Never render unsanitized HTML. External malware scanner only as an explicit optional dependency.
- R42 Inbound routes to signed webhook, local event stream, app handler, or ecosystem queue. Webhook needs timestamp/replay protection, idempotency, retry/DLQ, allow/deny, private-network/DNS-rebinding SSRF defenses, response/time bounds, redaction. Use evidence refs for raw MIME.
- R43 Normalize synchronous SMTP rejects and asynchronous DSNs into hard, soft, policy/content, quota, reputation/rate, auth/config, unknown. Deterministic rules are authoritative; optional AI only suggests unknown labels.
- R44 IP pools map deterministically/auditably by tenant, domain, kind, criticality, reputation; isolate transactional/marketing/critical/warmup reputation. Guard operates per-IP and per-pool.

## R45–R51: tenancy, auth, models, events, trace, observability, config

- R45 Multi-domain/tenant models: tenant, project/app, domain, credentials, policy, identity, pool, route, suppression scope, quota, event. Tenant boundaries are security boundaries with cross-tenant leakage/authorization tests.
- R46 Scoped API/SMTP/MCP/admin credentials: secure hash/storage, rotation/expiry/scope/tenant binding/least privilege/audit/revocation; never logs/secrets; do not accept long-lived secrets in unsafe CLI args. Reuse Kujo secret/private-file patterns.
- R47 Versioned canonical models before tables: Tenant, Domain, SendingIdentity, Message, Recipient, AttachmentRef, MessageAttempt, DeliveryRoute, QueueEntry, SMTPObservation, Bounce, Complaint, Suppression, Unsubscribe, IP, IPPool, ReputationSnapshot, ReputationSignal, WarmupState, DNSDesiredState, DNSObservation, DKIMKey, ProviderIntegration, Webhook, Event, Trace, AuditRecord. Immutable facts; recomputable derived state where practical.
- R48 Immutable versioned events: accepted, validated, policy_passed, queued, sending, remote_accepted, deferred, bounced, complained, suppressed, unsubscribed, rejected, quarantined, cancelled, dns_changed, dkim_rotated, reputation_changed, route_changed with causality/trace IDs.
- R49 Flagship trace command explains lifecycle, policy/suppression/key/route/pool/destination/reputation/MX/TLS/remote response/final state with timestamp, stable code, evidence ref, normalized metadata, no body secrets.
- R50 Structured logs/metrics/traces/events for queue, latency, retry/code/provider/auth/bounce/complaint/unsubscribe/reputation/warmup/TLS/webhook with high-cardinality control and Watchdog/RunLedger/OpenTelemetry-aligned integration.
- R51 Versioned config-as-code, schema/canonical format/deterministic diff, explicit overlays, secret references, migrations, frozen verification. Use ecosystem conventions and agent-readable files.

## R52–R61: safe mutation, research, security, tests, scale, lifecycle

- R52 Dangerous DNS/infrastructure uses inspect→plan→review→apply→verify→receipt with JSON action classes create/update/delete/unchanged/blocked/manual and heightened gates for active MX/DKIM/auth deletion.
- R53 Research current primary-source Gmail/Google Workspace, Outlook/Microsoft consumer, Yahoo/AOL, and Apple/iCloud guidance. Store dated thresholds/auth/alignment/unsubscribe/spam/TLS/rDNS/rate data as updateable provider requirements.
- R54 Maintain a current primary standards matrix for SMTP, IMF, MIME, submission, AUTH, SPF, DKIM, DMARC, ARC, DSN, enhanced codes, STARTTLS/implicit TLS, MTA-STS, TLS-RPT, one-click unsubscribe, DANE SMTP, SMTPUTF8, ARF. For each: required/optional/deferred, behavior, limitations, tests, source, evidence. No untested compliance claim.
- R55 Abuse defenses: per-key/tenant/domain/recipient/destination limits, quotas, anomaly/sudden-volume protection, credential rotation/revocation, conservative new credentials, complaint/bounce/reputation throttle/quarantine, allowed From identity, attachment/message limits, audit/operator workflows. Authentication does not prevent abuse by an authorized compromised account.
- R56 Formal security threat model: relay, credential/key/DNS compromise, cross-tenant access, parser/MIME exploits, resource/queue flooding, bombs, webhooks/SSRF/rebinding, command/path/log injection, secret leakage, TLS downgrade/cert mismatch, replays/forgeries, unauthorized unsuppression, reputation poisoning, provider credential abuse, dependency/supply-chain. Apply Kujo capabilities and Workcell.
- R57 Fuzz/property tests: SMTP commands/state/response, MIME/header/address, DKIM canonicalization, DSN, ARF, DMARC aggregate, TLS-RPT. Use Rust fuzz/property for runtime additions and best Kujo generation at language level. Keep logs under Muzzle and crashes as fixtures.
- R58 Differential interoperability: Kujo↔reference SMTP, independent DKIM verify both directions where applicable, MIME/DSN real fixtures. Test-only mature implementations may be oracles, not core.
- R59 Define and measure SMTP conns/sec, messages/sec, queue latency, memory/connection and queued metadata, streaming memory, API/webhook throughput, DKIM throughput, DNS cache, storage/trace overhead, crash recovery for tiny VPS, medium business, high-throughput node, and multi-node PostgreSQL when implemented. Gate claims to hardware/evidence.
- R60 Separate metadata/body/attachments/raw evidence, configurable retention, trace/event survival through body deletion via hashes/refs, appropriate sensitive-storage protection.
- R61 Preserve path to multiple API/inbound/outbound nodes, shared queue, safe leases/no queue-race duplicates, rolling upgrades/draining/config versions. Single-node v1 is acceptable only with tested stable multi-node contracts. Define schema/config/event/API versions, queue migrations, rollback/window; test interrupted migrations without losing queue/suppression/reputation.

## R62–R66: secrets, docs, development fixtures, examples

- R62 Key/secret lifecycle: safe stores/private files, strict permissions, no key in logs/CLI JSON/RunLedger/agent context, fingerprint-only receipts, backup/restore policy.
- R63 Documentation: README, quickstart, architecture, security/threat model, operations, deliverability/reputation/DNS/direct-relay/scale-HA/DR guides, API/CLI/SDK/MCP/agent references, troubleshooting/provider restrictions, AGENTS.md, llms.txt and optional llms-full, generated OpenAPI/schemas. Use Kujo docgen where material; include exact commands/schemas/scopes/failures.
- R64 Safe local development mode: no Internet mail by default; fixture/replay SMTP, sink mailbox, deterministic DNS and feedback/Postmaster fixtures, bounce/complaint/DKIM/webhook fixtures; explicit opt-in for live direct tests.
- R65 Sanitized cassettes for SMTP, provider APIs, reputation, DNS, complaints, TLS reports. No credentials/private body. Offline core Eval.
- R66 Runnable examples: transactional HTTP/SDK/DKIM/trace; authenticated TLS SMTP submission; inbound SMTP/bounded MIME/signed webhook; marketing+auto unsubscribe+suppression; hard bounce→suppression; complaint→suppression+reputation; deferral→throttle; direct unavailable→relay trace; safe DKIM rotation; scoped agent workflow through machine surfaces.

## R67–R74: acceptance evidence

- R67 Fresh fixture domain workflow: `kujo email init`, DNS plan/apply, host check, `kujo doctor email --deep`, server start, send, trace. CI uses adapters/fixtures plus explicit live checklist.
- R68 Open-relay gate attempts multiple unauthorized variants and blocks release if any succeeds; preserve privacy-safe evidence.
- R69 Authentication acceptance independently proves SPF authorization, DKIM validity, DMARC alignment, TLS submission, MTA-STS, TLS-RPT—not mere record existence.
- R70 Suppression acceptance proves accepted send→hard bounce→suppression→second pre-queue reject+stable reason+trace; repeat complaint and unsubscribe.
- R71 Repeated fixtures produce identical canonical config, DNS plans, policy, kinds, queue transitions, retry jitter/deadline, suppression, Doctor JSON, provider grouping, events; normalize intentional time/ID nondeterminism.
- R72 Crash tests during queued, leased, outbound, event, webhook, and DKIM plan/apply boundaries; verify recovery and duplicate protection.
- R73 Workcell hostile-input acceptance: oversized message/header/count, malformed/deep MIME, safe compressed-bomb limit, slow connection, invalid SMTP state/encoding, filenames, duplicate headers; no unbounded resource use.
- R74 Agent usability: scoped machine-only agent discovers capabilities, Doctor JSON/block reason, DNS plan, suppression, authorized transactional submit, trace, reputation without prose scraping or privileged key/DNS access.

## R75–R76: dependency policy, deliverables, final report and definition of done

- Existing MTAs (Stalwart/Postfix/Postal) are references/test oracles/optional adapters only. Document any indispensable external component, license, narrow boundary, security/operations, and replacement path. Never hand-wave enterprise claims.
- Deliver code for Kujo implementation, minimal core runtime additions, CLI, API, SMTP submission/inbound/outbound, parsing/routes, SDK/MCP, DNS/provider adapters, Guard, suppression, Doctor. Deliver all schemas/contracts, docs, Specs/Evals, RunLedger references, benchmark/security/fuzz/determinism/interoperability/crash/relay/agent evidence, gap/cross-repo/dependency/deferred/limitations/readiness reports.
- Final report must state what was built; architecture and repos; Kujo vs runtime/external components; surfaces; Doctor, Guard, suppression, inbound, direct/relay, scale/HA, standards/providers, security/fuzz/perf/Eval; limitations and evidence. Every incomplete item is explicit.
- Definition of done requires evidence of Kujo-native, deterministic, agent-first, modeled, authenticated, TLS/DNS/direct/relay/inbound/open-relay-safe, bounce/complaint/suppression/unsubscribe/reputation/warmup/pools, durable/recoverable/bounded/observable/machine-operable/documented/evaluated/benchmarked/interoperable, with stable contracts that scale without rewrite.

## Non-goals for v1

- Webmail, IMAP/JMAP mailbox hosting, calendar, contacts, or collaboration suite.
- UI-only control paths, hidden DNS mutation, implicit live delivery, LLM-controlled protocol or security decisions.
- Claims that are not backed by a test, benchmark, or clearly bounded documented limitation.

## Completion discipline

Start with Kujo and ecosystem inspection, PackWrite compilation, capability-gap matrix, primary-source research, Spec/Eval contracts, then bounded implementation loops. Difficult protocol/security work may be incomplete only when explicitly labeled with exact evidence, risk, and next action. The implementation must default to offline local fixtures and safe denial.
