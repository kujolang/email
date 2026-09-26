# Email repository hardening — September 25 continuation

Status: completed repository-local hardening. All nine fixes pass final
verification and all 20 configured Loop gates pass. Overall Loop remains partial
solely for ten external certification items. This record does not certify
production use.

## Repository and provenance

- Repository: Kujo Email; target branch `main`.
- Starting SHA: `0401092f5d5e08538540b4d29f4b29dbddd42d5c`.
- Implementation: `229df35` (SDK boundaries), `cc15383` (response allocation),
  `7c01783` (finite scheduler budget), `629040e` (Bash fixture portability),
  `8bdec61` (restart accounting), `bc188e2` (fresh fixture setup).
  Initial full verification passes at program snapshot `8ca08d8`; its later
  metadata commit is `3d6de04`, with no source/test changes during that run.
  The final candidate snapshot is `bc188e2b48884789736df677751097f393013585`.
- Ending verified program SHA: `bc188e2b48884789736df677751097f393013585`.
  Later commits contain documentation/evidence only; the final repository commit
  is discoverable in Git and the session handoff, avoiding a self-referential hash.
- Purpose: deterministic email submission, policy, durable scheduling and gated
  delivery with scoped CLI/API/SDK/MCP contracts.
- Dependencies: Kujo runtime, SQLite/PostgreSQL, native TLS/DNS/crypto/storage
  primitives; Python standard library and browser/Node Fetch for SDK transports.
  Local verification uses TypeScript, Python packaging, Eval, Spec, PackWrite,
  Workcell and Loop. No dependency was added or removed.
- RunLedger: `2026-09-26-codex-email-repository-hardening-2026-09-25-001`.

## Baseline

The clean starting checkout supplied the baseline; isolated detached worktrees
preserved intermediate and final verification. Raw output is retained under
`.muzzle/logs/audit-20260925-*` and `.muzzle/logs/audit-20260926-*`.
Both host verification runs select retained Kujo 1.3.1 binary SHA-256
`28490aa8367a8ef6d35efac0ae4c352262861f15e82e6e2e36ed6e3cc1c3e51f`.
Its source attribution is unknown; this is not a test of the published 1.3.1
release or of the current sibling runtime. Final native fuzzing separately uses
an immutable archive of sibling source `761c75a`, with build output inside Email.
The SDK benchmark uses Node 26.7.0; compilation uses TypeScript 4.2.4.

Before changes, an invalid synthetic bearer value containing CRLF escaped the
Python client as `ValueError`, including that value in both exception text and
the formatted traceback. TypeScript accepted invalid UTF-8 inside JSON by
silently replacing it with U+FFFD. The new real-loopback UTF-8 regression failed
against the original compiled SDK with “Missing expected rejection.”

## Findings

| ID | Priority | Area | Finding and evidence | Action | Status |
| --- | --- | --- | --- | --- | --- |
| EH25-01 | P1 | Credential errors | Python HTTP header validation reflected synthetic unsafe bearer material in its exception/traceback; constructors lacked consistent type/control validation | Validate nonempty printable ASCII credentials and URL types in all three SDK constructors before transport; preserve stable error code | Fixed; focused tests pass |
| EH25-02 | P2 | Response integrity | Default TypeScript decoder repaired invalid UTF-8; old SDK fails the new loopback test | Use fatal UTF-8 decoding and translate failure to existing response-invalid code/status | Fixed; focused tests pass |
| EH25-03 | P2 | Resources/performance | Default TypeScript responses were encoded again after bounded byte intake | Omit duplicate encoding only for the default transport; preserve the custom transport byte check | Fixed; measured below |
| EH25-04 | P2 | Agent documentation | Current migration described as 40, implemented release described as absent, fixed callback described as requiring interpreter, gated live delivery described as impossible | Correct current contracts and link authoritative upgrade/readiness records | Fixed |
| EH25-05 | P2 | Evidence integrity | Acceptance bound SDK tests but none of the three SDK implementations | Require SDK source hashes as well as regression tests in the acceptance gate | Fixed; fresh verification and acceptance retained |
| EH25-06 | P1 | Scheduler correctness | With three healthy queued messages, max-messages 1 and max-concurrency 4 processed all three; zero allocated quotas mean unlimited work | Cap active workers by a positive total budget and compare drain completion against actual workers | Fixed; focused real-SMTP regression passes |
| EH25-07 | P2 | Verification portability | Untouched baseline stops before the post-DATA crash fixture because Bash 3.2 treats an empty optional argument array as unset under nounset | Build one nonempty fixture argument array and append relay options; retain all assertions and deadlines | Fixed; direct/relay campaign passes 24 checks |
| EH25-08 | P1 | Restart accounting | One completed item followed by a child startup failure reported two completed items and successful finite completion | Distinguish supervisor cumulative RESTARTING receipts from child generation progress | Fixed; both engines, full verification and Workcell pass |
| EH25-09 | P2 | Fresh-checkout verification | Release SQLite/CLI fixtures assume ignored `.muzzle/reports` exists; fresh checkout stops with FileNotFoundError before exercising release | Each fixture creates its evidence parent before allocating a unique temporary directory | Fixed; standalone fresh-directory checks and full verification pass |

All nine findings are high-confidence, based on reproduced behavior or direct
implementation/documentation comparison. No P0 was identified in this pass.
This does not assert absence of undiscovered defects.

## Changes and regression coverage

EH25-01 changes `sdk/python/kujo_email.py`, `sdk/typescript/index.ts` and
`sdk/kujo/email.kujo`. Validation runs before header construction or an injected
transport. It does not trim or normalize credentials. Existing valid credential
behavior is preserved; invalid types, whitespace, controls, DEL and non-ASCII
now return `EMAIL_SDK_CLIENT_INVALID`. Python and TypeScript tests ensure no
transport call and no synthetic marker in the formatted exception. Kujo tests
exercise both VM and interpreter. Coverage lives in `sdk_failure_contract.py`,
`sdk_failure_contract.cjs` and `sdk_kujo_test.kujo` under `tests/`.

EH25-02 changes only TypeScript default transport decoding. Tests in
`tests/sdk_transport_security.cjs` use a real loopback HTTP server, including
byte-split valid `é🙂`, an invalid byte, overlong encoding and truncated encoding.
Valid text remains unchanged. Invalid data produces
`EMAIL_SDK_RESPONSE_INVALID` with HTTP status and without the raw body.

EH25-03 keeps the eight-MiB streaming bound. Custom transports still undergo
the additional UTF-8 byte-size check: a Unicode overflow regression would fail
if that check were replaced with JavaScript string length. Existing redirect
and oversize-before-EOF tests remain active. No timing assertion is added to CI;
functional bounds are stable regression gates, while timings are evidence.

EH25-04 affects `README.md`, `docs/SDK.md`, `docs/SECURITY.md`,
`docs/ARCHITECTURE.md` and `docs/AGENT_CONTRACTS.md`. These corrections introduce
no migration or new operational authority.

`docs/VERIFICATION.md` adds load-on-demand cold-fuzz setup and focused commands,
linked from `AGENTS.md`. The current pinned native build exceeded the product
Eval case's 900-second deadline during compilation under concurrent local work;
the target campaign is prepared separately without relaxing that deadline.
This records a setup constraint, not a runtime regression or capacity result.

EH25-05 strengthens `tests/quarantine_release_evidence.py`: accepted inputs must
include all three SDK implementations, their changed regression tests and the
scheduler integration. The historical receipt fails this stronger gate until
matching verification and hashes are retained. The four strict slice/product
Specs are required; this is not a hash-only refresh.

EH25-06 changes only scheduler allocation in `src/scheduler.kujo`. A finite
budget now starts at most `min(max_messages, max_concurrency)` workers, so zero
cannot accidentally become an unlimited worker quota. The configured concurrency
field is preserved; the worker array contains the active workers. Drain compares
against that actual count. Zero total budget retains its deliberate unbounded
meaning. The same capping pattern already exists in SMTP and HTTPS supervisors;
the webhook dispatcher already bounds each batch by its remaining budget.

The old one-worker scheduler test passes and missed this defect. The strengthened
`tests/scheduler_service.sh` seeds three messages and healthy reputation through
the normal fixture CLI. Its first form was masked by the separate new-domain
concurrency guard and returned zero processed; that failed attempt is retained.
The corrected fixture reproduces three accepted messages against a limit of one
on the old implementation. It asserts one delivery, two still queued, one active
worker, the unchanged response schema, subsequent delivery of the remaining two,
and the existing killed-child ambiguity/recovery behavior. No production
reputation limit is changed. `docs/OPERATIONS.md` documents finite allocation.

The SDK-only final campaign was deliberately stopped before changing scheduler
behavior; its partial log is retained. Acceptance requires a new uninterrupted
campaign with the scheduler correction included.

EH25-07 changes `tests/delivery_ambiguity_campaign.sh`, preserving the exact
direct/relay fixture arguments without an empty-array expansion. The original
full baseline exited 2 at this pre-existing shell error, before reaching Eval.
The corrected campaign passes all 24 post-DATA process-kill checks under the
same `/bin/bash` 3.2.57. A separate untouched-source Eval run collects the
remaining baseline results rather than treating the early stop as full coverage.
The expanded scheduler test also uses the SMTP fixture's existing ready-file
handshake so configuration time cannot consume its accept deadline. No deadline
was increased and no security assertion was removed.

EH25-08 was reproduced during the final scheduler review. The supervisor writes
cumulative progress into its next-generation `RESTARTING` heartbeat. If that
child exits before replacing the heartbeat, the old reconciliation code adds
the same progress again and may report successful completion without doing the
remaining work. The fix selects heartbeat state and adds progress only after a
child has replaced that supervisor receipt. Last-message diagnostics remain
preserved; no schema, migration or restart limit changes.

`tests/scheduler_restart.sh` appends regression cases to production declarations
and uses real migrations and supervised Kujo child processes. Three scenarios
cover failed startup after progress, genuine progress from two failed children,
and eventual third-generation recovery. Eight checks per engine include public
schema validation, with identical VM/interpreter output. The old source fails
the first assertion with processed=2 instead of 1; corrected source passes.
The fixture makes no network calls. Unit, existing scheduler Eval and Workcell
gates include it. Raw reproduction and focused results are in
`.muzzle/logs/audit-20260926-restart-{before,after-final}.log`.

The earlier complete verification snapshot is preserved in its original
worktree. This last correction is developed in a separate checkout and requires
its own final verification and updated isolated receipt; it does not inherit
acceptance merely from the prior seven fixes.

EH25-09 appeared in that fresh checkout: `make verify` passed static checks but
stopped before release assertions because its ignored evidence parent did not
exist. Both `tests/reputation_release_sqlite.py` and
`tests/reputation_release_cli.py` now create their parent with idempotent
`mkdir(parents=True, exist_ok=True)`, matching the existing quarantine fixture.
Temporary directories remain unique and cleaned normally; assertions and
deadlines are unchanged. The failed run remains in
`.muzzle/logs/audit-20260926-final3.log` rather than being overwritten.

## Performance and agent efficiency

See [raw paired measurements](../../evidence/sdk-boundary-hardening/performance.json).
The reproducible driver is `tests/sdk_response_benchmark.cjs`, invoked with
`node --expose-gc` and two compiled SDK module paths. Three alternating pairs
compare `229df35` with `cc15383`, so both sides already include the credential
and strict UTF-8 fixes and isolate the duplicate-encoding change. They
use twenty measured calls each after three warmups. The wire fixture is
6,291,524 bytes of valid Unicode JSON; Fetch returns a synthetic `Response`.
This measures SDK decoding work, not network or mail throughput. Host baseline
verification ran concurrently on both sides; JIT and contention affect timing.

| Metric | Before | After |
| --- | --- | --- |
| Redundant TextEncoder output per response | 6,291,524 bytes | 0 bytes |
| Median latency, pair 1 | 69.043 ms | 35.920 ms |
| Median latency, pair 2 | 41.205 ms | 36.661 ms |
| Median latency, pair 3 | 54.884 ms | 38.372 ms |
| Decoded result SHA-256 | `877a1ed6b6b8ea9515a1339d7012ccc857e806011585e192607160c089ae0ac1` | Identical in all rounds |

Byte counts measure the removed allocation, not total or peak process memory.
Output schemas and payload sizes are unchanged. No new token reduction is
claimed. Existing compact-output checks retain exact parsed parity and repeated
byte identity: queue output is 301 pretty / 245 compact bytes; DNS plan is
2,987 / 2,081 bytes on this baseline. Their 512/4,096-byte budgets remain intact.
Detailed compiler/test output remains in Muzzle rather than normal agent context.
No unsupported build-size, dependency-size or production-capacity claim is made.

## Review coverage and security limits

This pass combines source inspection, repository-wide searches and existing
behavioral suites. The review covers SDK header/URL/response/upload boundaries,
MCP credential and bounded projection contracts, HTTPS admission, scoped
authentication, quarantine release transactions, queue/scheduler supervision,
webhook destination policy, malware scanning, artifact retention, shared storage
and cluster disaster recovery. Source and tests preserve explicit capabilities,
tenant-scoped queries, suppression-first decisions, ambiguous-send handling,
bounded response intake and plan/apply authority.

Build/package declarations retain zero runtime SDK dependencies. Existing
deterministic packaging and schema/parity tests supply the regression checks.
No broad rewrite, cache, unmeasured query optimization or deletion of uncertain
code was justified. Historical deliverability and protocol evidence remains
dated; this pass makes no newly verified provider-policy claim.

Deep-security-scan remains skipped by the user's earlier direction. This is a
manual boundary review with tests, not an exhaustive security certification.
Real provider behavior, production-host isolation and sustained public load are
outside the local evidence. Fixtures never authorize Internet mail.

## Compatibility

Public APIs, CLI commands, emitted JSON schemas, configuration, environment
variables, storage formats and migrations are unchanged. Existing valid SDK
calls retain their behavior. Invalid credential inputs now fail deterministically
before transport; malformed TypeScript UTF-8 is rejected instead of repaired.
Custom transports remain trusted injected code subject to the existing byte
limit. No sibling source was modified; unrelated sibling untracked files remain
untouched. Consumers relying on invalid credentials or corrupt response bytes
will observe the intentional error correction. Finite scheduler runs now honor
their requested message limit when it is below concurrency; their worker arrays
may be shorter than the configured ceiling, as permitted by the existing schema.

## Verification receipt and remaining work

Baseline collection is complete: the wrapper stops at the pre-existing Bash
failure; the separate product Eval reports 139 passed, three failed, zero
skipped. See `evidence/sdk-boundary-hardening/baseline.json` for exact failures
and raw-output hashes. Final static/unit/integration checks and all 142 product
Eval cases pass with zero failures/skips. The current acceptance receipt binds
the verified inputs; the September 12 receipt is archived unchanged.
Focused SDK contract, live API, VM/interpreter, strict TypeScript, transport
security and custom Unicode-bound tests pass. Initial test-development failures
and infrastructure attempts are retained in Muzzle, not discarded.

Fresh Workcell run `wc-b1da52adc5aa44d2b8b35efbf027bb47` passed all 19
Kujo invocations and four configuration checks with network disabled, verified
output integrity and complete cleanup. Source snapshot is `8ca08d8`. The image
digest is `sha256:046141947ffc6e89b9fe6f0183dcd569c8e0f8a860889d09bab5661ff60bca09`;
its Linux runtime binary SHA-256 is
`02bda39a48bfd578b73ed658dafc7fb68961b1c454aa58c853f343bfb94ab5a8`.
That binary's source attribution is unknown. Static diagnostic warnings are
retained; runtime assertions pass. Docker Desktop was rejected by Workcell's
AppArmor policy. A local Colima run satisfied that policy without weakening it;
both task-started VMs were stopped afterward. No public listener was deployed.

The updated snapshot `bc188e2` also passes fresh Workcell run
`wc-babf137179744b5380ac46175b1efb5a`: 21 top-level Kujo invocations,
14 controlled child starts and four configuration checks, with the same
network-disabled image and unchanged resource limits. Integrity and cleanup
pass, no repository files changed, and Colima was stopped again. See
`evidence/sdk-boundary-hardening/workcell-restart.json`. The earlier 19-run
receipt is retained separately and does not cover the new restart regression.

The initial uninterrupted `make verify` finished successfully with 142/142
product Eval cases and zero failures/skips. Its exact scope is retained in
`evidence/sdk-boundary-hardening/verification-initial.json`. A fresh full run
for the last two fixes also passes at `bc188e2`: 142/142, zero failures/skips,
2,804,553 ms for product Eval. See
`evidence/sdk-boundary-hardening/verification-final.json` for the final runner,
log, summary, tool checks and SHA-256 evidence references. Source and tests were
unchanged during that uninterrupted run. Duration is verification elapsed time,
not product latency or a before/after throughput comparison.

The untouched baseline Eval also recorded a 120-second timeout in
`Destination-aware observed reputation signals` while native compilation and
the final suite ran concurrently. The same integration passes in final
`make test`; this does not retroactively turn the timed baseline into a pass.
The original deadline remains unchanged.
Its native-fuzz case also reached the unchanged 900-second deadline while
waiting on cold instrumented runtime compilation. The separate preparation
campaign subsequently passed: 629 gzip and 918 ZIP executions at ten seconds
configured per target, with no crash artifact, timeout or OOM. The first cold
target build took 101 minutes 8 seconds under concurrent local work; this is
build preparation, not fuzz execution or mail capacity. Source, generated lock
hashes, toolchain and raw log hash are retained in
`evidence/sdk-boundary-hardening/native-fuzz.json`. Neither baseline timeout is
counted as a pass. Final product Eval uses the prepared native cache.

- P0: none identified.
- P1: no validated repository-local issue remains open from this pass.
- P2: no validated repository-local issue remains open from this pass.
- P3: no cosmetic work proposed.
- Needs more evidence: all external certification gates, deployment-specific
  capacity, deliverability, and clean-host operator acceptance.
- Not worth changing: broad module rewrites, removing established response
  fields, or replacing bounded standard transports without evidence.
- Cross-repository implementation follow-ups: none introduced by these fixes.

## Commands and outcomes

Commands run from the checkout being tested. `KUJO` and `KUJO_BIN` select the
hash-identified retained runtime above. Sibling tool paths are absolute in the
detached worktrees; `${ECOSYSTEM}` below denotes
`/Users/robertdevore/2026/Kujolang/kujo-repos` and `${EMAIL}` its `email` directory.
No credentials appear in these receipts.

| Command | Outcome |
| --- | --- |
| `bash .muzzle/workflows/verify.sh` on untouched starting main | Exit 2: pre-existing Bash empty-array failure; baseline preserved |
| Product Eval on untouched starting main, output `.muzzle/reports/audit-20260925-baseline-eval` | Exit 1: 139 passed, three failed, zero skipped; exact command retained in `baseline.json` |
| `make verify EVAL_REPO=/Users/robertdevore/2026/Kujolang/kujo-repos/eval` | Exit 0; complete static/unit/integration suite and 142/142 product Eval; runner `.muzzle/reports/audit-20260926-final4.sh` preserves PATH, runtime and fuzz pins |
| `sh tests/scheduler_restart.sh` with retained runtime | Old source exits 4 at intended regression; corrected source passes eight checks per engine with identical output |
| `python3 tests/reputation_release_sqlite.py` and `python3 tests/reputation_release_cli.py` | Both pass independently with evidence parent initially absent |
| `FUZZ_SECONDS=10 bash tests/native_binary_fuzz.sh` | Exit 0 after separate cold preparation; gzip 629 and ZIP 918 executions; exact environment in `native-fuzz.json` |
| `${ECOSYSTEM}/workcell/bin/workcell run --file ${EMAIL}/.muzzle/reports/audit-20260925-workcell.json --repo ${EMAIL}/.muzzle/reports/audit-20260926-restart-worktree --output ${EMAIL}/.muzzle/reports/audit-20260926-workcell-tmp/results --no-pull --summary` | Exit 0; final run `wc-babf137179744b5380ac46175b1efb5a`; `DOCKER_CONTEXT=colima`, TMPDIR under Email, network none |
| `${ECOSYSTEM}/workcell/bin/workcell verify --run ${EMAIL}/.muzzle/reports/audit-20260926-workcell-tmp/results/wc-babf137179744b5380ac46175b1efb5a --json` | Integrity passes; cleanup complete; task-started Colima stopped |
| `$KUJO run ${ECOSYSTEM}/fence/fence.kujo -- check --format json` | 48 files, 121 imports, zero violations/warnings/skips |
| `${ECOSYSTEM}/spec/scripts/spec validate specs/<name>.spec.json --strict --json` for `email-v1`, `quarantine-release`, `sdk-boundary-hardening`, `scheduler-finite-budget` | All four pass with zero errors/warnings; new slices completed, product external gates remain open |
| `${ECOSYSTEM}/packwrite/bin/packwrite validate` | Pass, zero warnings |
| `python3 tests/quarantine_release_evidence.py` | Pass with fresh source/test/schema/Spec binding and final Workcell receipt |
| `${ECOSYSTEM}/kujo-workflows/loop-engineering/scripts/run-workflow.sh --config .loop-engineering/loop.yml` | Exit 0; all 20 gates pass, zero failed/blocked gates; overall partial solely for ten external checklist items; configured commit/push succeeds |
| `git diff --check 0401092` | Pass across the complete change set |

The native compile cache is prepared before timed Eval; its 900-second deadline
was not increased. The exact paired SDK benchmark commands and measurements
are retained in `performance.json`. Compact-output parity, deterministic protocol
fuzz, tenant/auth negatives, open-relay negatives, independent DKIM/SMTP checks,
process-kill recovery and bounded performance are included in the passing full
campaign. Optional deep-security-scan and external certification are not included.

Final Loop evidence is in `.loop-engineering/SUMMARY.md` and
`evidence/sdk-boundary-hardening/loop.json`; its full output remains in
`.muzzle/logs/audit-20260926-loop.log`. Implementation/evidence integration is
committed in small changes and pushed. No sibling repository source was changed;
the pre-existing untracked Kujo probe outputs were preserved. Both detached
verification worktrees remain clean so their ignored raw evidence stays available.
