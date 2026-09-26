# September 25–26 hardening evidence

Program snapshot `bc188e2` fixes nine validated findings. This is local fixture
acceptance, not production certification. The [audit](../../docs/audits/repository-hardening-2026-09-25.md)
records contracts, changes, commands and remaining limits.

- [Final verification](verification-final.json): uninterrupted static, unit and
  integration checks plus 142/142 Eval, zero failures/skips; four strict Specs,
  PackWrite and Fence. Source/test files were unchanged during verification.
- [Input-bound acceptance](../quarantine-release/acceptance.json): current
  implementation, regression and contract hashes. The older receipt is archived
  unchanged beside it as `acceptance-20260912.json`.
- [Final Workcell](workcell-restart.json): network none, 21 top-level Kujo runs,
  14 controlled child starts, four configuration checks; integrity and cleanup
  pass. Host and isolated runtime binaries are hash-identified but their source
  attribution is unknown. No sibling runtime was changed in this pass.
- [Paired performance](performance.json): synthetic SDK decoding removes
  6,291,524 bytes of duplicate encoding per sampled response; result hashes
  match. This does not measure peak memory, tokens or production mail capacity.
- [Baseline failures](baseline.json): 139/142 Eval; Bash 3.2 fixture defect and
  two timed cases under contention/cold build. Failures remain failures.
- [Late regressions](late-regressions.json): reproduced restart double-counting
  and fresh-checkout fixture failure, followed by passing focused regressions.
- [Native fuzz preparation](native-fuzz.json): pinned source, generated lock
  hashes and 1,547 gzip/ZIP executions with no crash, timeout or OOM. Cold build
  preparation is separate from the unchanged timed Eval deadline.
- [Intermediate verification](verification-initial.json) and [earlier Workcell](workcell.json)
  cover the first seven fixes only; current acceptance uses the final receipts.

Full raw output remains at the hashed Muzzle paths in these receipts. Local
paths are evidence references, not packaged public artifacts. Configured gates
are recorded in [Loop Engineering](../../.loop-engineering/SUMMARY.md); the ten
external gates remain open in [production readiness](../../docs/PRODUCTION_READINESS.md).
