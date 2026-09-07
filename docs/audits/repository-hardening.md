# Repository hardening audit — 2026-09-07

Status: in progress. This report does not certify production readiness.

Repository: `kujolang/email`; branch `main`; starting SHA
`2ceef3db7c680180cc740ede3a3c2b20d5a0c30e`. Ending SHA: pending.
Email is a Kujo implementation of scoped submission, inbound processing,
durable delivery, reputation and operational control. Dependencies include the
Kujo runtime, SQLite, optional PostgreSQL and S3 adapters, TLS/OpenSSL fixtures,
and optional externally supervised ClamAV. SDK runtime dependencies remain zero.
Only Email is writable in this audit. External certification remains excluded.

## Baseline

The starting tree was clean and matched `origin/main`. Existing SDK unit and
transport tests passed; the first TypeScript transport invocation used a wrong
relative module path and was rerun successfully with its absolute path.
Fresh full verification runs against a detached checkout of the starting SHA
under `.muzzle/reports/mega-baseline/email`. The initial current-directory run
was intentionally stopped before implementation to freeze source provenance;
its partial log is retained and is not a full pass.

Commands, receipts and final results will be completed after verification.

## Findings ledger

| ID | Priority | Area | Finding | Evidence | Action | Status |
|---|---|---|---|---|---|---|
| MH01 | P1 | Policy | Negative signals release an existing quarantine into DEGRADED/THROTTLED/WATCH | Both-runtime `mega-reputation-baseline-*.json`: delivery allowed, manual release false | Preserve quarantine and check authoritative state during snapshot apply | Implemented; verification in progress |
| MH02 | P1 | Correctness | String `contains` returns 0/1; comparisons against false bypass validation and disable HTTPS dynamic route parameters | `mega-contains-probe.kujo`; source-to-dispatch review | Correct typed predicates; add real HTTPS and parser regressions | Implemented; verification in progress |
| MH03 | P2 | SDK errors | Malformed Python envelopes raise AttributeError; both SDKs accept non-Boolean success and arbitrary error-code objects | `mega-sdk-baseline.json` | Validate success type and bounded code projection, retain detailed response separately | Implemented; verification in progress |
| MH04 | P2 | SDK filesystem | Opening a FIFO blocks before regular-file validation | Two-second subprocess reproduction with no FIFO writer | Nonblocking open followed by existing descriptor checks | Implemented; focused regression passed |
| MH05 | P2 | SDK routing | Trace identifiers alter URL path/query | Captured transport URL in SDK baseline | Bound safe identifiers consistently in three SDKs | Implemented; both-runtime Kujo regression passed |
| MH06 | P1 | Query cost | Queue selection and tenant-event paging scan unrelated history | 100,000-row query plans and repeated timing | Add transactional migration 40 indexes | Implemented; verification in progress |
| MH07 | P2 | Documentation | Security/architecture status prose contains superseded implementation limitations | Source and retained verification compared with current documents | Consolidate current status references without erasing historical evidence | Pending |

## Performance and efficiency

Exploratory measurement on the same 100,000-row SQLite fixture, warm cache,
11 samples per query:

| Query | Before median | Experimental indexes median |
|---|---:|---:|
| Due queue selection | 19.956657 ms | 0.019936 ms |
| Target-tenant event page | 25.025700 ms | 0.801461 ms |

These measure SQL execution only, with 100 eligible queue rows and 100 target
events among unrelated history. They do not measure SMTP, HTTPS acceptance,
production capacity or isolate VM startup. Final migration-backed measurements
and resource costs remain pending. Raw experiment:
`.muzzle/reports/mega-query-index-experiment.json`.

Malformed SDK reason codes now use a bounded 128-byte code projection. Detailed
response payloads remain available through the existing error response field.
This is a byte bound, not a tokenizer measurement or a global response-size claim.

## Compatibility

Valid SDK methods, return envelopes, credentials, HTTP routes and message
formats retain their existing contracts. Invalid response success types, unsafe
trace IDs and malformed error-code values now fail predictably. No new runtime
dependency or environment variable is introduced. SQLite target version becomes
40; old binaries deliberately reject newer schema history. Stop services, back
up state, upgrade together and retain a version-39 backup for rollback. Do not
delete migration history to downgrade. PostgreSQL schema stays at version 8.

## Review and verification still in progress

The full source, persistence, protocol, resource, concurrency, dependency and
agent-output review is not yet closed. Security claims remain limited to named
reproductions and tests. Final test receipts, full baseline/final comparison,
Spec/Eval/Loop gates, documentation reconciliation and commits are pending.

Cross-repository follow-up already recorded: Workcell must preserve the selected
Docker endpoint between inspection and launch and enforce no-pull behavior.
No sibling change is included here. The ten external gates remain in
[`PRODUCTION_READINESS.md`](../PRODUCTION_READINESS.md).
