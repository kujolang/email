# Email hardening continuation — 2026-10-12

Status: six fixes complete; uninterrupted final `make verify` passes, including
142/142 Eval with zero failures or skips. Source-matched isolated Workcell passes
31 top-level invocations with verified integrity and complete cleanup. The fresh
unchanged baseline and first final campaign failed in SMTP fixture startup;
both failures and the intentionally interrupted retry remain preserved. Explicit
setup readiness and fenced webhook completion pass final regression coverage.
All ten external certification gates remain incomplete. No production claim.

Repository: `kujolang/email`, `main` starting at
`0478038c8a172be2214c52bb8ebfa28ce691b38c`. Initial fixes used a detached worktree
so the baseline read unchanged source. Ending verified program/test SHA:
`701d95e6184962cb13eef1fb70e3f036133ca322`; final verification ran from main.
Subsequent documentation, Spec status and evidence commits do not change the
verified program. The final metadata commit is recorded in Git and Strata.

Email is a Kujo-native submission, delivery and inbound-processing service with
deterministic policy, scoped machine interfaces and durable queue state. Core
dependencies remain Kujo, SQLite/PostgreSQL and TLS/crypto runtime primitives;
independent Python/OpenSSL protocol fixtures and Spec/Eval/Workcell provide
verification. Python and TypeScript SDK runtime dependency counts remain zero.
No dependency was added, removed or updated; no sibling source was changed.

## Baseline and review scope

The unchanged starting commit has September 26 acceptance. This is historical
evidence, not a substitute for the new `make verify` baseline. Both host campaigns
use the retained source-pinned Kujo `3efa60c` executable (SHA-256
`1dbdf860b2c8ff1122e356e237ef717ec0f130b80471cec4a29c15dd661d5cce`).
Native fuzz source and target cache are explicit. Node is v26.7.0, Python 3.10.5
and TypeScript 4.2.4. The runner's UTC date may be October 13; the user-facing
session began October 12 and continued October 13 in America/Detroit.

The continuation reviews authentication and canonical control snapshots,
SDK transport/response allocation, HTTPS framing/body limits, shared CAS
publication, webhook lease completion, DNS/S3 request boundaries,
MCP dispatch/pagination, packaging/dependency inputs and verification
contracts. Existing architecture/security/traceability and earlier audit records
cover the unchanged wider service; fresh regression campaigns exercise those
contracts. This is bounded manual review with executable negatives, not a claim
that every possible defect or attack path has been eliminated. The previously
skipped deep-security-scan remains skipped.

| ID | Priority | Area | Finding | Evidence | Action | Status |
| --- | --- | --- | --- | --- | --- | --- |
| OCT-01 | P1 | Credential identity | Issued 97-byte credentials accepted suffix aliases beyond bcrypt byte 72 | Actual authenticator probe; `credential_auth_test.kujo`; PostgreSQL control regressions | Bind the existing full-token fingerprint and bcrypt in the shared verifier | Fixed; both engines and PostgreSQL pass |
| OCT-02 | P2 | Authentication failures | Corrupt bcrypt data raised instead of returning a stable denial | Malformed-verifier probe and unit regression; no authentication bypass observed | Contain verifier exceptions and require Boolean true | Fixed; regression passes |
| OCT-03 | P1 | SDK memory | Small fragments retained excessive per-chunk objects despite a byte limit | [Memory receipt](../../evidence/hardening-20261012/sdk-memory.json); original fails the new 96-MiB heap gate | Use one geometrically grown, byte-bounded buffer | Fixed; exact payload and heap gate pass |
| OCT-04 | P2 | SDK response parity | Python accepted UTF-16/32 and non-JSON numeric constants | `tests/sdk_failure_contract.py` includes invalid and valid controls | Decode strict UTF-8 with optional BOM; reject NaN/Infinity literals | Fixed; regressions pass |
| OCT-05 | P2 | Verification reliability | SMTP accept time included queue/configuration/plan setup | Both failed campaigns; six startup boundary cases; corrected 78-assertion interoperability run | Explicit bounded setup readiness before connection acceptance | Fixed; focused regressions pass |
| OCT-06 | P1 | Webhook correctness | A stale HTTP result overwrote a replacement lease when the worker name was reused | [Before/after HTTP receipt](../../evidence/hardening-20261012/webhook-lease.json) and dual-engine boundaries | Fence completion by tenant, state, owner and acquired expiry; require one updated row | Fixed; stale success/failure and valid completion tests pass |

Confidence is high for all six findings: each has an executable reproduction or
counterexample and regression coverage. OCT-06 raw before/after probes are
`audit-20261013-webhook-lease-probe.log` and
`audit-20261013-webhook-lease-fixed.log`; the committed reproducer is
`tests/webhook_lease_integration.py`.

OCT-01 does not permit guessing an arbitrary user's credential: an accepted
alias still needs the entire authenticated prefix. It violates exact bearer
identity and weakens the intended full-token binding. All supported credentials
already store a SHA-256 fingerprint of the complete random token, including in
immutable cluster snapshots. No hash-format migration or token replacement is
needed. Incorrect externally imported fingerprints fail closed.

## Changes and compatibility

- `src/credential_auth.kujo` now owns the shared complete-token check;
  `src/cluster.kujo` uses it after the existing canonical snapshot, revocation
  and expiry checks. Neither scope nor tenant authority changes. The new
  `tests/credential_auth_test.kujo` exercises exact/altered/truncated/extended
  tokens, telemetry non-mutation, corrupt hashes, fingerprint mismatch, expiry,
  revocation and scopes in both engines. Existing PostgreSQL control tests now
  deny altered issued tokens against real canonical snapshots.
- `sdk/typescript/index.ts` grows one owned byte buffer up to the existing
  eight-MiB limit. Redirect refusal, intake cancellation, UTF-8 validation,
  request deadline and custom-transport byte checks remain. The new
  `tests/sdk_fragmented_response.cjs` runs one million one-byte fragments in a
  child with a 96-MiB V8 heap and verifies exact decoded content. This budget
  may be intentionally revised with a new measured baseline; do not remove the
  gate or merely increase it to hide per-fragment retention.
- `sdk/python/kujo_email.py` explicitly decodes UTF-8 and rejects non-JSON
  numeric constants, returning the existing `EMAIL_SDK_RESPONSE_INVALID`.
  The failure-contract test preserves UTF-8/BOM and string-literal controls.
- Makefile, existing product Eval cases, slice Spec and isolated harness gain
  the regressions. Product Eval case count stays 142; coverage within cases grows.
  No tests or assertions were removed. Transport limits and Eval deadlines
  remain unchanged; fixture setup gains the separate bounded phase below.
- Single-session SMTP fixtures now use the same explicit readiness protocol as
  scheduler fixtures. A shared helper bounds setup separately (180 seconds,
  matching the existing multi-session default). The network accept deadline
  stays 60 seconds; the Eval deadline stays 480 seconds. Setup publishes readiness
  immediately before the delivery command. Three new tests distinguish delayed
  readiness, missing readiness and a missing client after readiness; the earlier
  three startup/connection tests remain. This changes test orchestration only.
- `webhook_delivery_commit` centralizes the owned-lease completion predicate.
  The existing acquired expiry fences worker-name reuse without a migration.
  All five preflight-error exits and normal transport completion use the same
  conditional update; zero updated rows returns `EMAIL_WEBHOOK_LEASE_LOST`
  without a committed-state claim. Unit tests cover changed owner/tenant/expiry,
  terminal state, replay, preserved preflight telemetry and valid retry/success.
  The independent HTTP fixture deterministically reclaims an expired lease
  before returning 204 or 503 and verifies the entire replacement row survives.
  Remote delivery remains at least once; a lost lease cannot undo a request
  already accepted by its endpoint.

Public APIs, CLI commands, supported file formats, database schemas, configuration
and environment variables are unchanged. Valid credentials and valid JSON retain
their response shapes and error contracts. Altered token aliases, corrupt
verifier state and non-contract response encodings are intentionally denied.
External callers relying on those invalid inputs must correct their inputs.
The helper exports and lost-lease error code are additive. A stale worker now
receives failure instead of a false success; valid owned completion is unchanged.
No package/release was published.

## Measured impact

The synthetic fetch-stream probe compares the same 262,212-byte JSON and exact
decoded value. It samples retained memory after GC at EOF, before JSON decoding.
No network is used. Existing baseline/final test processes were also active;
wall-clock timing and process RSS are therefore retained as observations, not
claimed throughput or peak-memory improvements.

| Measurement | Before | After |
| --- | ---: | ---: |
| Retained JS heap delta at EOF | 61,837,544 bytes | 29,136 bytes |
| Retained array-buffer delta at EOF | 0 bytes | 524,288 bytes |
| Probe elapsed observation | 610.246 ms | 1,120.640 ms |
| One-MiB / one-byte-fragment / 96-MiB heap gate | fails (heap exhaustion) | passes |
| Decoded 262,212-byte probe payload | exact | exact |

The optimization trades per-fragment object retention for bounded contiguous
storage; this pair does not demonstrate a latency improvement. Normal small
responses initially allocate at most a four-KiB buffer, rather than reserving
eight MiB for every request. Production capacity remains unproved.

Agent output keeps stable envelopes, existing compact projections, 128-byte
SDK error-code checks and the 2,048-byte handoff gate. No tokenizer reduction is
claimed. Raw logs and synthetic payload handling stay outside normal context.
No speculative cache, unsupported dead-code deletion or cosmetic rewrite was
introduced.

## Verification receipt

Full output is retained under `.muzzle/logs/audit-20261012-*`; compact JSON and
reproducer programs are under `.muzzle/reports/audit-20261012/`.

| Command | Result |
| --- | --- |
| `make verify` on unchanged main | failed in `smtp_interop.sh`: the fixture's 60-second accept deadline elapsed; static/unit and preceding integration checks passed, including 108 integration assertions |
| `KUJO_BIN=<pinned> bash -x tests/smtp_interop.sh` on unchanged main | rerun passed all 78 assertions with unchanged code and deadlines; original failure retained |
| `make verify` in implementation worktree | failed at the same SMTP fixture accept deadline; retained as `audit-20261012-final.log` |
| `python3 tests/smtp_fixture_startup_test.py` | six boundary cases pass, including separate setup and accept failures |
| `KUJO_BIN=<pinned> bash tests/smtp_interop.sh` after readiness correction | 78 assertions pass; raw log `audit-20261013-smtp-ready.log` |
| first main-checkout retry via `verify-final-retry.sh` | intentionally stopped during integration before changing webhook source; interruption receipt retained, not a completed campaign |
| `<pinned> run tests/webhook_lease_test.kujo`, repeated with `--interpreter` | passed |
| `KUJO_BIN=<pinned> python3 tests/webhook_lease_integration.py` | passed for stale 204 and 503 responses |
| `KUJO_BIN=<pinned> bash tests/sdk_clients_test.sh` | passed |
| `<pinned> run tests/credential_auth_test.kujo`, repeated with `--interpreter` | passed |
| `KUJO=<pinned> bash tests/postgres_cluster_control.sh` | passed, both engines |
| `node tests/sdk_fragmented_response.cjs <compiled SDK>` | old fails bounded heap; new passes |
| `node --expose-gc fragmentation.cjs <compiled SDK>` | exact payload before/after; measurements above |
| `spec validate specs/credential-identity.spec.json --strict --json` | passed after correcting the draft status spelling |
| `workcell inspect --file <retained definition> --summary` | passed; network none, 2 CPU / 1 GiB / 300 seconds |
| `workcell run --file <retained definition> --repo <exact-commit shallow clone> --no-pull --summary` | passed at `701d95e`, 31 top-level invocations, 14 controlled children, four configuration checks; network none and cleanup complete; prior 29-call receipt retained separately |
| `workcell verify --run <run-directory> --json` | passed manifest and receipt integrity; [receipt](../../evidence/hardening-20261012/workcell.json) |
| `bash .muzzle/reports/audit-20261012/verify-final-lease.sh` | uninterrupted `make verify` passed: static/unit/integration checks, 142/142 Eval, zero failed/skipped and `git diff --check`; [receipt](../../evidence/hardening-20261012/verification-final.json) binds exact runner/log hashes |
| strict validation of all seven configured product/slice Specs; PackWrite validation; Fence and coverage checks | passed; Fence has zero violations/warnings and the denied-dependency control passes |

Workcell preparation rejected an output directory outside its permitted root,
then a dirty source, then timed out cloning the full loose-object history. A
task-owned shallow clone retains the exact source commit and tree and completes
the same isolated-clone preparation without increasing any deadline. The first
executed container exposed an incorrect newly added `--allow-db` argument; it
was corrected to the runtime's documented `--allow-database`. That failed
container exited before the hostile tests and completed cleanup; it is not
passing evidence. All attempts remain under `.muzzle/reports/audit-20261012/`.

During the corrected SMTP rerun the host's one-minute load average reached
approximately 589, with concurrent compilation and around 1,000 processes.
The read-only `host-load.json` receipt records executable names without arguments.
The corrected focused test passed, but its elapsed time exceeded the existing
480-second combined Eval case deadline. This is not a capacity benchmark or a
passing timed Eval result. No unrelated jobs were stopped and no deadline was
increased. The subsequent complete campaign passed the original timed gates.

## Remaining work

- P0: none validated in this bounded pass.
- P1: public-host capacity and operational certification remain unproved.
  Complete local regression acceptance does not establish deployment readiness.
- P2: previously recorded upstream temporary-directory guarantees and nightly
  selector follow-ups remain separate from Email source changes; no new runtime
  dependency was introduced by these fixes.
- Needs more evidence: all ten external certification gates, current provider
  requirements at commissioning, repeated deployment-representative profiling.
- Not worth changing: speculative abstractions, supported response schemas,
  mature crypto/HTTP dependencies and retained historical evidence.

Use `agent/PRODUCTION_CERTIFICATION_HANDOFF.md` for operator-selected domain,
host, route, budget and public-service authority. No infrastructure, public DNS,
Internet mail or production credentials were used during this continuation.
