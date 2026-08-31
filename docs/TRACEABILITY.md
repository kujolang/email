# Requirement traceability

The full requirement text is in `MEGA_PROMPT.md`. This matrix records honest implementation disposition.

| Requirements | Disposition | Implementation | Verification/evidence |
|---|---|---|---|
| R01–R06 principles | partial | `src/core.kujo`, machine envelopes, local-only fail-closed defaults | `tests/core_test.kujo` |
| R07–R11 discovery/workflows/gaps | partial | PackWrite `agent/`, Loop config, gap report | PackWrite validation; `.loop-engineering/` |
| R12–R16 boundary/architecture/CLI/Doctor | partial | architecture, SQLite CLI, Doctor states | core tests; smoke/Eval |
| R17–R21 typing/API/SDK/MCP/schemas | partial | message policy, authenticated loopback HTTP submission/trace/suppression API, public one-click route contract, OpenAPI, JSON schemas, MCP manifest | 35 API integration checks and schema/Eval gates; SDKs/public HTTPS deferred |
| R22–R26 SMTP/TLS/DNS/host/routes | partial | versioned inbound/submission state, fixture-gated STARTTLS inbound and scoped AUTH submission listeners, reply parser/signed serializer/client, DNS desired/verify, TLS host readiness; Kujo core commits `5d9fdc2`, `32df023`, `bd1fdd0`, `d7c7db2` | 30 state assertions, 9 relay negatives, 21 SMTP assertions, 21 outbound, 23 inbound and 32 submission independent interoperability/security checks, DNS-auth/TLS fixtures |
| R27–R31 queue/retry/Guard/warmup/feedback | partial | WAL queue/leases/attempts, deterministic retry, explicit multi-signal Reputation Guard, enforced rate/concurrency/quarantine/warmup ceilings, conservative warmup, deterministic pools, persistent snapshots and normalized transactional DSN/ARF ingestion | 17 core, 31 Guard/warmup/pool, 23 parser and 91 integration checks; authenticated provider feeds/source-IP binding/destination counters deferred |
| R32–R38 complaint/suppression/unsubscribe/auth | partial | bounded DSN/ARF normalization, suppression gate, consent policy, automatic HMAC one-click URL/headers/POST-to-suppression flow, DNS plan, SPF static/budget analysis, DMARC policy/alignment evaluation, relaxed RSA-SHA256 DKIM signer/artifact verifier, fail-closed selector rotation lifecycle and signed SMTP wire | 24 unsubscribe, 23 feedback and 33 auth-policy checks plus API/CLI/DKIM/SMTP oracle tests; public HTTPS/key rotation, authenticated durable report ingestion, recursive SPF/live auth and DKIM inbound verifier deferred |
| R39–R44 hostile inbound/MIME/webhook/bounce/pools | partial | bounded SMTP session/DATA policy, loopback listener with private raw evidence/body-free metadata, bounded MIME parser and threat-model adapter boundaries | 28 state, 23 listener interoperability/security, 9 relay-negative and 19 MIME adversarial checks; streaming/auth/decode/webhook/pools deferred |
| R45–R51 tenancy/auth/models/events/trace/config | partial | shared tenant-bound bcrypt credential contract across HTTP/SMTP, scopes, revocation/expiry, sender authorization, immutable events and tenant-scoped body-free trace | 45 CLI integration, 35 API and 32 SMTP submission checks; full adversarial/multi-tenant campaign deferred |
| R52–R61 mutation/research/security/scale/lifecycle | partial | plan-only DNS, dated matrices, threat model | docs/Eval; fuzz/load/multi-node deferred |
| R62–R66 secrets/docs/local/replay/examples | partial | local state exclusion, docs, deterministic clock fixture | quickstart; broad examples deferred |
| R67–R74 acceptance | partial | local fresh-domain, relay-negative, suppression/determinism paths, scoped agent API workflow and logical lease-expiry recovery | live/process-kill/ambiguous-outbound/hostile/full-agent gates incomplete |
| R75–R76 deliverables/DoD | incomplete | foundation only | `docs/PRODUCTION_READINESS.md` |
