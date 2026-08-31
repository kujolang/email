# Evidence index

| Evidence | Result | Path/reference |
|---|---|---|
| PackWrite package | valid, 0 warnings | `agent/` |
| Loop Engineering iteration 001 | partial; all configured gates passed; mandate remains incomplete | `.loop-engineering/iterations/001/` |
| Spec validation | valid, strict, 0 warnings | `specs/email-v1.spec.json` |
| Kujo parse/check | pass | Muzzle verify log and Loop gate log |
| Deterministic core tests | 12 pass | `tests/core_test.kujo` |
| Local integration | 9 pass including idempotency and hard-bounce suppression | `tests/integration.sh` |
| Eval | 9/9 pass for foundation suite | `.eval-results/summary.json` |
| Muzzle verification | success | `.muzzle/reports/verify-1788150083282-6c99bcbeb21a4202947cec3d7ace9f49.md` (local generated evidence) |
| Fence | pass, 0 violations | `fence.toml`; command evidence in session/RunLedger note |
| Workcell | isolated, no-network hostile-policy fixture pass; manifest verified | local run `wc-ab175451594d4352a859ce7a92661dee` and `workcell.json` |
| RunLedger | in progress | `2026-08-31-codex-kujo-email-v1-foundation-001` |

The Workcell fixture validates bounded security-policy inputs and path-traversal fixture recognition; it is not a MIME/SMTP parser fuzz result. Production SMTP/TLS/DNS, fuzzing, live deliverability, interoperability, crash recovery, hostile MIME and performance evidence do not exist and are explicitly blocked/incomplete in `docs/PRODUCTION_READINESS.md`.
