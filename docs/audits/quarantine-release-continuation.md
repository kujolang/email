# Quarantine release continuation receipt

Status: local implementation accepted; all 18 Loop gates pass, with zero blocked
or failed gates. Overall Loop verdict remains partial for external certification.
No production-readiness claim.
Starting Email main SHA: `d4dbe2724d0e6c9eb594c7f4fad2763a0c0dc6ca`.
Implementation commits `17fd148` (atomic release), `e51b486` (offline SMTP),
`5e57c63` (transaction ownership) and `5bd0179` (performance fixture) are pushed
to Email main. Ending verified implementation SHA:
`5bd01798b0573539842ebe6600199fb6fe7083dd`. The final documentation commit is
recorded in the Loop receipt and Git history. This receipt supplements the completed historical
repository-hardening audit; it does not replace its original measurements.

## Implementation

`src/reputation_release.kujo` supplies the shared SQLite/PostgreSQL authority.
The CLI requires a private credential file and `email:reputation:release`, a
domain-wide plan hash, audit reason, evidence reference, idempotency key and
actual-clock expiry. Release coverage retires only named historical snapshots;
new quarantine remains binding. Audit, event, receipt, coverage, NEW snapshot
and conservative warmup reset commit together. Existing history is preserved.
SQLite migration 41 and PostgreSQL migration 9 add authority tables. Backup
inventories include both tables. See `../QUARANTINE_RELEASE.md` for upgrade
restrictions and the intentionally limited initial operator surface.

## Verification retained

All paths below are repository-local ignored Muzzle evidence.

| Command / evidence | Result |
| --- | --- |
| `bash tests/repository_hardening.sh`, `.muzzle/logs/release-baseline.log` | Baseline focused regressions passed |
| `python3 tests/reputation_release_sqlite.py`, `.muzzle/logs/release-protected-authority.log` | Both engines passed, including the 4097-row history bound and exact preservation of nonempty suppression, queue and ambiguous delivery-execution records |
| `python3 tests/reputation_release_cli.py`, `.muzzle/logs/release-cli-concurrent.log` | Actual CLI schemas, deterministic plans, actual clock, concurrent apply/replay and private-file negatives passed |
| `bash tests/reputation_release_postgres.sh`, `.muzzle/logs/release-postgres-rollback.log` | Both engines passed, including control rotation, revocation, audit-failure rollback and backward-clock quarantine |
| `bash tests/reputation_release_postgres.sh`, `.muzzle/logs/release-postgres-concurrent.log` | Both engines passed; two concurrent applies produce one committed effect and one replay |
| `../spec/scripts/spec validate specs/quarantine-release.spec.json --strict --json`, `.muzzle/logs/release-spec-resumed.log` | Passed, no errors or warnings |
| `bash tests/reputation_release_postgres.sh`, `.muzzle/logs/release-warmup-race-after.log` | Both engines passed with an existing warmup record, stale warmup rejection and concurrent release replay |
| `python3 tests/reputation_release_cli.py`, `.muzzle/logs/release-warmup-cli-after.log` | Passed, including read-only post-release warmup plan and fresh warmup apply |
| `make verify`, `.muzzle/logs/release-after-restart-verify.log` | Checks, units, migration and indexed-query tests passed; interrupted at SQLite quarantine fixture startup, exit 128 |
| `python3 tests/sqlite_quarantine_snapshot.py`, `.muzzle/logs/release-snapshot-restart-focused.log` | Focused rerun passed |
| Remaining Makefile commands, `.muzzle/reports/release-tail-receipts.jsonl` | Unsubscribe rotation passed; DNS integration failed with fork exhaustion, exit 128; later commands not run |
| `bash tests/migrations.sh`, `.muzzle/logs/release-full-verify-retry.log` | Includes migration-41 rollback and concurrent recovery; passed |
| `bash tests/postgres_cluster_database_dr.sh`, `.muzzle/logs/release-postgres-dr-populated.log` | Passed; populated release rows and coverage restored exactly, plus existing tamper/key/reconciliation/crash checks |
| `make verify`, `.muzzle/logs/release-full-verify.log` | Interrupted by host process exhaustion at unsubscribe-key test |
| `make verify`, `.muzzle/logs/release-full-verify-retry.log` | Passed checks/units and integrations through inbound DMARC; interrupted by host process exhaustion at general integration |

Host runtime: `.muzzle/reports/mega-tools-runtime/kujo`, SHA-256
`28490aa8367a8ef6d35efac0ae4c352262861f15e82e6e2e36ed6e3cc1c3e51f`;
source attribution remains unknown. PostgreSQL runs used the existing private
Colima PostgreSQL-16 fixture and Linux runtime `/var/tmp/kujo-linux-target/release/kujo`,
SHA-256 `9e67be6b761e33eb30739d7895ff4feb30d6c97ff2a7eca31201417f907ec81c`,
source `114a5a9`. They used `PATH=/usr/lib/postgresql/16/bin:$PATH`,
`PGHOST=127.0.0.1`, and `TOKIO_WORKER_THREADS=2`. No external credentials.

No new capacity improvement is claimed. Existing 100,000-row index regression
again passed result equivalence and retained CAS metadata. New plans are tested
below 2048 bytes; this is a bound, not a before/after token improvement.

## Additional validated defects

| ID | Priority | Evidence | Fix |
| --- | --- | --- | --- |
| QR1 | P1 | `.muzzle/logs/release-warmup-race-before.log`: release failed with an existing warmup row; `min` returns a float unsuitable for PostgreSQL integer binding | Convert the bounded reset ceiling explicitly to integer |
| QR2 | P1 | `.muzzle/logs/release-warmup-race-reproduced.log`: an evaluation calculated at ceiling 100 overwrote a completed reset to 10 | Serialize PostgreSQL warmup with release, recheck the prior ceiling, and roll back stale evaluations; SQLite reads and writes warmup in one immediate transaction |
| QR3 | P2 | `.muzzle/logs/release-linux-continuation-20260912.log`: concurrent SMTP fixture unexpectedly resolved live DMARC DNS and deferred both messages in a loopback-only namespace | Supply an explicit strict DMARC fixture and require two persisted DMARC passes; production DNS and rejection policy are unchanged |
| QR4 | P1 | `.muzzle/logs/release-transaction-ownership-before-20260912.log`: both engines return a begin-transaction failure but remove a caller's pending SQLite marker | `5e57c63` tracks transaction ownership. SQLite/PostgreSQL tests in both engines prove nested plan/apply fails while preserving pending caller writes and caller-controlled rollback; focused suites and isolated Workcell pass |
| QR5 | P2 | The baseline Eval performance case exceeded 300 seconds; source inspection found the same missing DMARC fixture as QR3 | `5bd0179` supplies an explicit strict DMARC fixture, waits for the corresponding HTTPS or SMTP service-control state instead of a fixed sleep, and requires every benchmark inbound message to pass DMARC. Focused benchmark and final full Eval pass |

These are repository-local correctness failures, not evidence of Internet
deliverability or production capacity. A trusted operator can still explicitly
evaluate warmup using new metrics after release; the delivery reputation cap
remains independently enforced.

## Exact continuation

### 2026-09-12 superseding verification

Uninterrupted `bash .muzzle/workflows/verify.sh` passes with exit zero: all
`make verify` checks/tests, 142/142 product Eval with no failures/skips,
PackWrite and strict product Spec. Eval duration is 2,704,203 ms. The completed
release Spec also validates with no errors or warnings. Source, tests and
schema hashes remain unchanged throughout the run. The committed
[acceptance receipt](../../evidence/quarantine-release/acceptance.json) binds
those inputs, runtime and raw-log hash. All QR1–QR5 findings are fixed and
covered by the accepted verification. Final configured gates are recorded in
the [Loop summary](../../.loop-engineering/SUMMARY.md).

The handoff is reduced from 3548 bytes to the measured `handoff_after` value in
that receipt, with a 2048-byte regression budget. Required headings, upgrade
constraints, runtime provenance and certification boundaries remain explicit;
detail is retrieved through canonical links. This measures bytes, not tokens.

Compatibility: CLI adds `reputation release` and a dedicated credential scope;
existing commands/envelopes remain supported. SQLite/PostgreSQL schema versions
and backup inventories advance as documented in the release contract. No
existing HTTP, SDK or MCP schema or environment variable is changed by QR1–QR5.
Nested release calls now preserve caller-owned transactions while returning
the existing database-failure contract. External consumers must observe the
documented database upgrade/restore procedure. No Internet mail was sent.

The first complete product Eval reports 140 passed, two failed, zero skipped.
Its fuzz case lacked Cargo/Rustup on the namespace's PATH; the installed pinned
workflow passes after explicitly supplying that path and its existing target
cache. The performance case timed out at its unchanged 300-second limit and
passes independently with QR5 corrected. Preserve
`.muzzle/reports/release-baseline-eval-summary-20260912.json`; this is a failing
baseline, not final acceptance. The final verification above uses the QR4 fix
and corrected benchmark/environment.

The corrected benchmark accepted eight HTTPS and eight SMTP messages with no
errors at concurrency two: HTTPS 0.662 accepted messages/second with p95
3266.839 ms, SMTP 13.457 messages/second with p95 171.984 ms. Evidence:
`.muzzle/reports/release-performance-fixed-20260912.json` and
`.muzzle/logs/release-performance-fixed-final-20260912.log`. Execution was on
September 12; the report's September 5 timestamp is the fixed fixture clock.
These are Linux-local observations, not a paired comparison with historical
macOS measurements or a production-capacity claim. A first attempted startup
wait checked the wrong service-control table and failed; the corrected version
checks the explicit table for each service without increasing any deadline.

Final uninterrupted verification ran from Email `5bd0179`, with source,
test and schema hashes frozen in
`.muzzle/reports/release-final-inputs-20260912.json`. Its log is
`.muzzle/logs/release-linux-final-20260912.log`; its zero exit receipt and fresh
142/142 Eval supersede the earlier staged baseline for current acceptance.

QR4 was developed in a detached worktree while the baseline stayed unchanged.
Commit `488ffc4` became `5e57c63` on main. Focused SQLite, CLI and PostgreSQL
suites pass in `.muzzle/logs/release-ownership-focused-20260912.log`. Workcell
run `wc-dc6da3bf792749cda5b332a36cc739de` passes the updated release tests and
all 19 workload invocations, with no changed files and complete cleanup.
Integrity passes in
`.muzzle/reports/release-workcell-ownership-integrity-20260912.json`.
This supersedes the earlier isolated run for final release-source coverage.

Host process exhaustion persisted after restart, including a one-job OpenSSL
build. Verification now runs in the existing Colima Linux VM. Email's full
campaign and its owned PostgreSQL fixture share a private network namespace
with loopback only; the unrelated default PostgreSQL service is untouched.
The first Linux campaign passed through compressed DMARC but hit disk exhaustion
at open-relay fixture startup (exit 2); concurrent cold compiler builds filled
the VM's 20 GB root volume. Only disposable owned compiler caches were removed,
and the Email runtime hash was reverified. The continuation replays the exact
`make -n verify` command suffix beginning at that interrupted test, including
the full Eval. This is staged verification, not an uninterrupted `make verify`.
Both failed builds and the test failure remain retained, not reclassified.
Commands and per-command exits are in
`.muzzle/reports/release-verification-commands-20260912.txt` and
`.muzzle/reports/release-linux-continuation-20260912.jsonl`.

The new `tests/reputation_release_crash.py` holds an advisory-lock gate in a
BEFORE-audit trigger, waits until the real release worker reaches it, then kills
the worker after receipt, coverage, snapshot and warmup writes. Both engines
prove rollback and a successful non-replay retry. Evidence:
`.muzzle/logs/release-crash-20260912.log`.

Workcell run `wc-3bd7167f842c4d2e8e295959319199bf` passes the existing hostile
workload plus the new SQLite release suite in both engines: 19 Kujo invocations,
four configuration checks, network none, no changed files and complete cleanup.
The source snapshot is `39ba7baf173034cf39ac479e8495df1bb715e855`; this is an
isolated verification snapshot, not an Email branch commit. Its production
source matches the implementation at that snapshot. The later PostgreSQL crash helper
and Fence configuration are outside that snapshot's coverage. Receipt integrity
passes in `.muzzle/reports/release-workcell-integrity-20260912.json`; the full
run is under `.muzzle/reports/release-workcell-output-20260912/`.
The existing image reports static recursion-depth warnings; runtime assertions
pass. This is not warning-free image evidence.

That diagnostic defect is fixed separately in Kujo commit `d054d87`: early
returns from expression inference no longer leak recursion depth. All 28 type
checker tests pass, including 2002 sequential shallow builtin calls, and Rust
formatting passes. The commit is pushed to
`codex/kennel-tool-import-isolation`; the Workcell image was not rebuilt.

PackWrite and both strict product/release Specs pass with no warnings. Fence
passes with zero violations, warnings or skipped imports after registering the
new shared release module in its existing library zone. Logs use the
`release-*-20260912` names under `.muzzle/logs/` and `.muzzle/reports/`.
Workcell's exact 1.2.1 runtime build and all required acceptance commands pass
against a hash-matched Linux-local snapshot, including 249 release-report
checks and 23 adapter tests with zero failures/skips. Commit `e2915a3` is pushed
to Workcell main. Shared-mount latency and unsupported Node 18 caused prior
failures; required bounds and integrity checks are unchanged. Optional live
provider/OCI matrix gates are outside this local fixture acceptance. Details:
`../workcell/docs/email-endpoint-hardening.md` from the repository root.

Kujo fuzz acceptance completes in `4c64b91`, pushed to the runtime branch:
five runner contracts and five native targets pass (lexer 221630, parser 92068,
XML 3783, gzip 2048, ZIP 2179 executions). Each target has 20 seconds configured;
no crash artifacts, timeout or OOM failure occurred. Source and dependency-lock
hashes remain unchanged. See `../kujo/docs/FUZZ_REPRODUCIBILITY.md` from the
repository root and its retained Muzzle receipt. This is bounded smoke evidence,
not exhaustive security coverage. Current RunLedger:
`2026-09-12-codex-email-final-acceptance-after-host-recovery-001`.

### Prior pause (2026-09-08)

1. Restore reliable host process creation before another full host campaign.
   Restarted attempts also reported `Resource temporarily unavailable`, even
   with compiler jobs limited to one. Bounded sampling in
   `.muzzle/reports/process-pressure.jsonl` captured 2705 processes, including
   1419 defunct children and 417 Git processes parented by the Codex background
   executable (PID 61473, ChatGPT parent 61141). This is observed attribution,
   not proof of the underlying spawning/reaping cause. Fully stop that app and
   its background process before resuming. Do not classify failed attempts as passes.
2. Finish full relevant Email verification,
   142-case Eval, strict Spec/PackWrite/Fence/Loop and isolated Workcell evidence.
   Add remaining concurrency/crash cases justified by final source review.
3. Finish the Workcell changes in the sibling checkout separately: launch now
   uses `--pull=never`, preserves host Docker selectors, and blocks implicit
   client-config proxies from entering undeclared workload environment. Both
   engine endpoint fixtures and quality gate passed. Full Workcell acceptance
   remains incomplete: host process failures and pinned-Linux fixture failures
   must be distinguished from changes using Workcell's required runtime pin.
   The focused real Colima run subsequently passed with no wrapper:
   `wc-a2a9067562f045fb8175bbf298a4c2b1`, receipt integrity verified, cleanup
   complete. Evidence is sibling `workcell/.muzzle/reports/endpoint-live.UB1WaN/`.
   Desktop Docker's missing AppArmor was correctly rejected; no gate was weakened.
4. Kujo predicate type metadata and fuzz toolchain/lock follow-ups are now
   implemented. Predicate inference was verified by 27 type-checker tests,
   VM/interpreter result-type parity and formatting; commit `1b694de` was pushed
   to `codex/kennel-tool-import-isolation`. Fuzz-runner contracts passed 5/5,
   but native fuzz acceptance remains pending. Its build was interrupted
   by host process exhaustion, not a discovered fuzz crash. A new parity fixture
   initially used unsupported string method syntax; it was corrected to the
   supported global function, and the unsupported method claim was removed.
   Workcell quality discovery now selects 49 repository files instead of 469
   filesystem matches (419 were generated runtime files); its quality gate
   passed, and commit `3999f11` was pushed to main. Docker endpoint tests passed
   again; the required-runtime build still failed on process creation. Docker
   changes and fuzz changes remain uncommitted pending their full gates.
5. Update evidence indices and traceability only to the scope actually proved,
   then commit/push small verified changes. Keep external certification pending.

The private PostgreSQL fixture is `/var/tmp/email-followup-pg`. Stop only that
owned fixture with PostgreSQL-16 `pg_ctl -D /var/tmp/email-followup-pg stop` after
verification; do not stop unrelated services. The owned fixture and bounded
process sampler were stopped at this pause. Latest RunLedger continuation:
`2026-09-08-codex-email-restart-acceptance-verification-001` (partial).

## Durable handoff

Strata handoff `25204b45-1baf-495f-a3f3-ea494de2dedf` was updated with a dated
superseding state, verified fixes, pushed commits, evidence references and exact
remaining acceptance work. Exact and conceptual retrieval passed.

SignalBox stored only the unresolved host process issue:
`cap_a95d7e7b-bef0-4abf-ad8e-a64ab44f3bdf`,
`sig_b5aec46a-177a-4e4a-a769-131a6444f9c6`.
Exact IDs and conceptual retrieval passed. No matching duplicate was found;
resolved fixes and routine verification summaries were rejected as captures.
