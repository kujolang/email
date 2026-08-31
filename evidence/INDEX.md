# Evidence index

| Evidence | Result | Path/reference |
|---|---|---|
| PackWrite package | valid, 0 warnings | `agent/` |
| Loop Engineering iterations 001–003 | Kujo/tests/PackWrite passed; generated-evidence trailing whitespace caused repeated diff-gate block and was normalized afterward | `.loop-engineering/iterations/` |
| Spec validation | valid, strict, 0 warnings | `specs/email-v1.spec.json` |
| Kujo parse/check | pass | Muzzle verify log and Loop gate log |
| Deterministic core tests | 17 pass, including DNS-auth, TLS-readiness, queue-result and lease-recovery fixtures | `tests/core_test.kujo` |
| Local integration | 35 pass including idempotency, mode-0600 DKIM rotation/verification/activation/grace/audited retirement, lease ownership, retry scheduling, result persistence, expired-lease recovery and hard-bounce suppression | `tests/integration.sh` |
| Eval | 9/9 pass for foundation suite | `.eval-results/summary.json` |
| Kujo DNS runtime | bounded MX/TXT/PTR/TLSA, DNSSEC proof and capability tests pass | `kujolang/kujo` commit `5d9fdc2` |
| Kujo TLS runtime | verified client/server/STARTTLS round trip, stream-consumption and capability tests pass | `kujolang/kujo` commit `32df023` |
| SMTP wire contracts | 18 assertions for multiline/partial replies, enhanced classification, bounds, injection rejection, dot stuffing, deterministic serialization/plans | `tests/smtp_test.kujo` |
| SMTP interoperability | 19 checks prove Kujo client -> independent Python fixture, verified TLS 1.3, STARTTLS/post-upgrade EHLO, active-selector DKIM wire insertion, bounded DATA, remote acceptance, body-free output and downgrade refusal | `tests/smtp_interop.sh`, `tests/smtp_fixture.py` |
| DKIM canonicalization/signing | 16 Kujo assertions plus 3 independent checks prove relaxed canonicalization, RFC empty-body SHA-256, RSA-SHA256 signing, From coverage, public DNS encoding/matching, tamper failure, OpenSSL signature verification and independent body hashing | `src/dkim.kujo`, `tests/dkim_test.kujo`, `tests/dkim_test.sh` |
| Muzzle verification | final success | `.muzzle/reports/verify-1788150479760-bda9c950139a46c192dbc83a742792ea.md` (local generated evidence) |
| Fence | pass, 0 violations | `fence.toml`; command evidence in session/RunLedger note |
| Workcell | isolated, no-network hostile-policy fixture pass; manifest verified | local run `wc-ab175451594d4352a859ce7a92661dee` and `workcell.json` |
| RunLedger | in progress | `2026-08-31-codex-kujo-email-v1-foundation-001` |

The Workcell fixture validates bounded security-policy inputs and path-traversal fixture recognition; it is not a MIME/SMTP parser fuzz result. Live Email DNS/TLS commands now consume tested Kujo runtime primitives. Logical queue lease-expiry recovery is tested, but production SMTP, fuzzing, live deliverability, external interoperability, process-kill/ambiguous-outbound recovery, hostile MIME and performance evidence do not exist and are explicitly incomplete in `docs/PRODUCTION_READINESS.md`.
