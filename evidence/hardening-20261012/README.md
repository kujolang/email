# October 12–13 hardening evidence

The [audit](../../docs/audits/repository-hardening-2026-10-12.md) records four
credential/SDK corrections, fixture startup and stale webhook completion fixes.
Full host verification passes at `701d95e`: 142/142 Eval, zero failed/skipped.
[Final verification](verification-final.json) binds the preserved runner and log;
[acceptance](../quarantine-release/acceptance.json) binds tested inputs.

- [SDK memory](sdk-memory.json): same synthetic fragmented response before and
  after, exact decoded content, retained-at-EOF memory and bounded-heap regression.
  This is not a production latency, throughput or token measurement.
- [Workcell](workcell.json): exact source commit, network-disabled execution,
  unchanged resource limits, verified manifest, complete cleanup and raw hashes.
  The shallow source copy preserves the original commit/tree while avoiding a
  full-history clone timeout. Failed preparation and harness attempts remain under
  `.muzzle/reports/audit-20261012/`; none count as passing runs.
- [Webhook lease](webhook-lease.json): real HTTP counterexample before the fix,
  preserved replacement after the fix, and dual-engine completion boundaries.
  Current Workcell includes 31 invocations. Its earlier 29-invocation component
  receipt is retained as `workcell-before-webhook.json`.

The fresh unchanged baseline failed in `smtp_interop.sh` with an accept timeout;
the unchanged focused rerun passed all 78 assertions. The first final host run
repeated the timeout; explicit bounded setup readiness now precedes acceptance.
Six startup tests pass, including independent setup and connection failures.
Preserve all outcomes.
The original logs are `.muzzle/logs/audit-20261012-baseline.log` and
`.muzzle/logs/audit-20261012-smtp-baseline-trace.log`.

The host campaigns use the retained Kujo `3efa60c` binary and immutable runtime
source from `.muzzle/reports/certification-20260926/`. Native fuzz uses the retained
`.muzzle/reports/audit-20260925-fuzz-target` cache and two build jobs. The first
final campaign ran in `.muzzle/reports/audit-20261012/worktree`; task-owned
sibling `eval` and `fence` symlinks resolve existing dependency paths. The passing
full campaign ran from the main checkout using
`.muzzle/reports/audit-20261012/verify-final-lease.sh`. The preceding retry was
intentionally stopped before modifying source after reproducing the webhook race.
No sibling source or production service was modified.

All ten external gates remain incomplete. See the authoritative
[production assessment](../../docs/PRODUCTION_READINESS.md).
