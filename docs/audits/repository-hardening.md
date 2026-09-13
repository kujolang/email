# Repository hardening audit — 2026-09-07

Status: implementation and final staged verification complete; documentation gates are recorded in the Loop receipt. This report does not certify production readiness.

Repository: `kujolang/email`; branch `main`; starting SHA
`2ceef3db7c680180cc740ede3a3c2b20d5a0c30e`. Implementation ending SHA:
`c8aad0b744d7b40816e5b0aa1774e54de0c76b1d` (final implementation and regression-fixture commit). Later commits record evidence and handoff only.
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

The fresh baseline failed at the preexisting SMTP fixture preparation deadline. Later baseline stages were not executed. Final verification used retained staged continuations and a complete 140-case product Eval; it was not one uninterrupted command.

## Findings ledger

| ID | Priority | Area | Finding | Evidence | Action | Status |
|---|---|---|---|---|---|---|
| MH01 | P1 | Policy | Negative signals release an existing quarantine into DEGRADED/THROTTLED/WATCH | Both-runtime `mega-reputation-baseline-*.json`: delivery allowed, manual release false | Preserve quarantine and check authoritative state during snapshot apply | Verified |
| MH02 | P1 | Correctness | String `contains` returns 0/1; comparisons against false bypass validation and disable HTTPS dynamic route parameters | `mega-contains-probe.kujo`; source-to-dispatch review | Correct typed predicates; add real HTTPS and parser regressions | Verified |
| MH03 | P2 | SDK errors | Malformed Python envelopes raise AttributeError; both SDKs accept non-Boolean success and arbitrary error-code objects | `mega-sdk-baseline.json` | Validate success type and bounded code projection, retain detailed response separately | Verified |
| MH04 | P2 | SDK filesystem | Opening a FIFO blocks before regular-file validation | Two-second subprocess reproduction with no FIFO writer | Nonblocking open followed by existing descriptor checks | Implemented; focused regression passed |
| MH05 | P2 | SDK routing | Trace identifiers alter URL path/query | Captured transport URL in SDK baseline | Bound safe identifiers consistently in three SDKs | Implemented; both-runtime Kujo regression passed |
| MH06 | P1 | Query cost | Queue selection and tenant-event paging scan unrelated history | 100,000-row query plans and repeated timing | Add transactional migration 40 indexes | Verified |
| MH07 | P2 | Documentation | Security/architecture status prose contains superseded implementation limitations | Source and retained verification compared with current documents | Consolidate current status references without erasing historical evidence | Implemented |
| MH08 | P2 | Cluster API | Exported submission wrapper indexes missing/non-object fields before validation | Starting implementation fails new null-input case with `Invalid index operation` | Defer field validation safely to canonical admission validator | Both-engine regression passed |
| MH09 | P2 | MCP contract | Tool schema advertises unsupported `security` kind; trace IDs can alter paths; arbitrary upstream codes enter RPC errors | Canonical message policy and real MCP dispatch review | Advertise supported kinds, validate trace IDs and bound reason-code projection | Integration passed |
| MH10 | P2 | Developer workflow | Verification assumes a specific user's installation and current directory | Absolute Make/Eval, PackWrite and Spec paths | Resolve sibling tools and enter the repository before verification | Verified |
| MH11 | P1 | SDK stream bounds | Python HTTP framing reads a growing upload to EOF despite a smaller declared Content-Length | Real stdlib framing sent 13 bytes for a declared 7-byte body | Yield at most the admitted length in 64 KiB chunks; reject premature EOF and close transport | Growth, truncation and wire-bound regressions passed |
| MH12 | P1 | Policy ordering | Scope precedence, same-second hash ordering and legacy healthy records can hide quarantine | Actual SQLite delivery allows global quarantine bypass; real PostgreSQL same-second writes fail the new quarantine assertion | Prioritize retained applicable quarantine over automatic snapshots; share SQLite selection between evaluation and delivery | Expanded historical/timestamp regressions passed in both engines |
| MH13 | P2 | Test reliability | Crash fixture deadlines include key generation/preparation and then VM startup | Frozen baseline accept timeout; Linux direct worker exceeds premature MAIL deadline | Start listener after preparation; use existing accept bound for startup and unchanged MAIL bound after TCP connection; print boundary diagnostics | Crash recovery passes on both hosts; connection-marker regression passes on both Python versions |
| MH14 | P1 | Worker provenance | Launcher does not export its chosen entry path; workers infer code from caller directory | Wrong-directory old-launcher reproduction executes current workers despite frozen parent entry | Export canonical entry path; run HTTPS tests from unrelated directory containing a sentinel worker | Outside-directory sentinel regression passed |
| MH15 | P1 | Operations | Reputation requires manual quarantine release but exposes no supported release command | CLI dispatch, snapshot writers and `manual_release_required` contract; Security already identifies the missing command | Preserve fail-closed quarantine; require an explicit authorized, scoped, replay-safe release contract before implementation | Open; needs contract first |
| MH16 | P2 | Relay input | Qualified-domain validation rejects supported single-label TLS names; malformed IP input throws instead of returning a structured error | Starting-SHA reproduction accepts localhost then throws for malformed IP; final PostgreSQL scheduler passes | Separate hostname and mail-domain validation, catch invalid IP parsing, preserve failed test assertion exit status | Both-engine and live PostgreSQL regressions passed |

All implemented findings have high confidence from executable reproductions or
direct contract mismatches. MH01 affects delivery authorization and persistent
policy; MH02 affects HTTP dispatch, SPF syntax and address/credential checks;
MH03–05 and MH09 affect SDK/MCP transport and error contracts; MH06 affects
SQLite query work and migration integrity. None is claimed as a demonstrated
unauthenticated Internet compromise.

## Performance and efficiency

Retained paired migration-backed measurement on the same 100,000-row SQLite fixture,
warm cache, 11 samples per query:

| Query | Before median | Migration 40 median |
|---|---:|---:|
| Due queue selection | 56.784950 ms | 0.021328 ms |
| Target-tenant event page | 57.562391 ms | 1.184551 ms |

These measure SQL execution only, with 100 eligible queue rows and 100 target
events among unrelated history. They do not measure SMTP, HTTPS acceptance,
production capacity or isolate VM startup. Database growth is 1,388,544 bytes,
including migration and one lease/event mutation. Two concurrent CLI upgrades
took 14,421 ms on this contended host; that is not an isolated startup benchmark.
Both queries return exactly the same hashed rows. The stable regression ratchet
bounds SQLite VM work below 10,000 steps rather than imposing a flaky latency
threshold. The measured after counts are less than 100 and approximately 1,300
steps respectively. [Full measurements](../../evidence/repository-hardening/query-measurements.json).

Malformed SDK reason codes now use a bounded 128-byte code projection. Detailed
response payloads remain available through the existing error response field.
This is a byte bound, not a tokenizer measurement or a global response-size claim.
A 32,768-byte malformed reason now produces a 24-byte Python exception message;
the full response is retained. [Measurement](../../evidence/repository-hardening/sdk-error-projection.json).
No memory, build-time, binary-size or end-to-end capacity improvement is claimed.
SDK runtime dependency counts remain zero; no cache or extra service was added.

## Compatibility

Valid SDK methods, return envelopes, credentials, HTTP routes and message
formats retain their existing contracts. Invalid response success types, unsafe
trace IDs and malformed error-code values now fail predictably. No new runtime
dependency or environment variable is introduced. SQLite target version becomes
40; old binaries deliberately reject newer schema history. Stop services, back
up state, upgrade together and retain a version-39 backup for rollback. Do not
delete migration history to downgrade. PostgreSQL schema stays at version 8.

CLI commands, successful API envelopes, configuration files and production
environment variables retain their existing contracts. Migration-status schema
target/history bounds advance to 40. The new `EMAIL_QUERY_INDEX_REPORT` variable
only selects a test report path. MCP removes an enum value that canonical
submission already rejected; valid consumers are unaffected. Unsafe SDK/MCP
identifiers and malformed upstream responses now fail before transport or emit
the existing generic reason code. SDK versions are unchanged and no package
was published.

Upgrading can re-enforce retained quarantines that older automatic evaluation
bypassed. A later healthy snapshot is not proof of an authorized manual release.
Timestamp fields retain their exact input values; the fix does not invent or
advance clocks. Normal non-quarantine scope ordering remains unchanged.

## Changes and regression coverage

- **Quarantine:** reorder pure evaluation after severe signals but before
  ordinary degradation/recovery; preserve the legacy core transition too.
  SQLite begins its write transaction before replay/state checks and uses the
  scheduler's shared current-scope selector. Both backends compare only the
  applicable quarantine records before ordinary scope-specific policy.
  PostgreSQL takes the existing tenant/domain
  advisory lock before replay/state checks. `reputation_test.kujo`, observed
  CLI integration, `sqlite_quarantine_snapshot.py` and the PostgreSQL snapshot
  fixture cover negative signals, zero capacity, stale writes, replay, scope,
  domain-wide quarantine, same-second hash ties, clock regression and legacy
  automatic bypass records. An earlier audit test assumed a newer healthy row
  represented an authorized release. Source review established that no such
  release contract exists; the strengthened test now requires continued denial.
  The SQLite harness includes production declarations verbatim and replaces
  only CLI dispatch; it does not copy the writer's implementation.
- **Typed predicates:** correct string membership absence to integer `0` in
  HTTPS routing, SPF analysis/evaluation, feedback, unsubscribe, credential
  intake, IP/address and PostgreSQL input guards. Array membership remains
  Boolean. Independent HTTPS clients now exercise trace, feedback and
  unsubscribe paths, including authorization and nested-path negatives.
  SPF invalid macro letters/delimiters follow the
  [RFC 7208 section 7.1 grammar](https://www.rfc-editor.org/rfc/rfc7208.html#section-7.1).
- **SDK/MCP:** validate Boolean success, nested error fields and bounded codes;
  preserve error details separately. Python opens uploads nonblocking before
  descriptor validation, so a FIFO without a writer cannot hang admission.
  The default Python HTTP transport sends only the admitted file length in
  64 KiB chunks and rejects premature EOF, with real stdlib HTTP framing
  captured deterministically without a socket. Three SDKs and MCP bound trace
  IDs to safe characters before transport.
  New Python/Node hostile-input tests and both-engine Kujo transport negatives
  are integrated into existing SDK verification.
- **SQLite work:** migration 40 creates `queue_due_idx` over active queue states
  and `events_tenant_cursor_idx`. It skips historical table reconstruction when
  upgrading a current v39 database, preserving CAS backend/reference metadata.
  The 100,000-row test verifies interrupted rollback, concurrent startup,
  foreign-key integrity, real leasing and exact query-result equivalence.
  The retained final fixture keeps message and queue states consistent;
  static assertion counts were removed from expanded test receipts to avoid
  reporting stale totals.
- **Developer contracts:** Make/Eval and Muzzle resolve sibling tools, Muzzle
  enters the repository, product Eval gains three regression cases, and the
  focused slice has three executable gates. Security prose now points to the
  current readiness assessment rather than contradicting implemented rotation
  and provider adapters. The launcher now exports its selected entry path to
  child services rather than letting workers infer another implementation from
  the caller's directory. Native HTTPS tests start outside the repository to
  exercise that contract. No protocol feature was removed or advertised anew.
- **Fixture ordering:** the frozen baseline independently exposed a crash-test
  SMTP accept timeout. Listener startup now follows key generation and queue
  preparation in both direct and relay cases. Linux then exposed a second
  premature deadline: the parent counted VM startup against its MAIL wait.
  An optional fixture connection marker separates the existing 60-second
  accept bound from the unchanged 10-second MAIL wait and five-second socket
  operations. Tests prove the marker is absent before connection and present
  before EHLO. The process-kill and ambiguous-send recovery assertions remain
  unchanged; the full crash test passes with this phase-aware synchronization.

## Review coverage and limits

| Area | Reviewed boundaries / evidence |
|---|---|
| State and concurrency | Submission idempotency, immediate SQLite transactions, migration replay, leases, STARTED/ambiguous delivery recovery, PostgreSQL coordination, scoped reputation and warmup; new stale-write regressions |
| Authentication and tenant isolation | Shared credential validation, HTTP/SMTP scopes, revocation/expiry, authorized sender identities, feedback bindings, suppression mutation, MCP local-origin policy and SDK transport; existing tenant/authorization/relay negative suites |
| Protocol and parsing | SMTP command/DATA state, MIME bounds, IMF/SMTPUTF8 rejection, SPF macros, DKIM/DMARC, DSN/ARF and unsubscribe; parser tests, independent Python/OpenSSL peers and bounded fuzz campaigns |
| Remote inputs and secrets | Cloudflare/provider credentials, DNS approval/replay, webhook pinned DNS/private-address/redirect controls, TLS requirements, secret-file permissions and body-free projections; existing negative/interoperability suites |
| Storage and operations | Private spool/CAS publication, retention plan/apply, object loss, S3/PG DR adapters, worker supervision, restart/drain and service limits; migration preservation and existing crash/lifecycle suites |
| Resources and performance | Queue/event history scans measured directly; process startup, repeated authentication, body buffering, cache/response caps, subprocess confinement and persistent event growth reviewed without speculative rewrites |
| Contracts and agent context | CLI/API/schema/SDK/MCP shape, compact JSON parity, bounded error projection, documentation discovery, quiet raw evidence and focused Eval; no tokenizer-based claim |
| Dependencies and dead weight | Kujo/native runtime, SQLite/PG, optional S3/ClamAV, zero-runtime-dependency SDKs, deterministic packaging and systemd launchers. No dependency removal justified. 91 tracked generated backup files total 162,609 bytes; only 16 are identical, mostly tiny badges. Retain historical evidence rather than cosmetic deletion. |

This is a manual source/contract review with named executable evidence, not an
exhaustive security proof. The deep-security-scan workflow remains skipped at
the user's direction. No LLM participates in runtime policy or readiness.
Runtime-specific interpreter type warnings remain visible in raw logs.

## Cross-repository follow-ups

These are the original audit findings. The dated
[continuation receipt](quarantine-release-continuation.md) records subsequent
fixes and acceptance; preserve the measurements and source provenance below as
historical evidence.

1. **Kujo, P2:** string `contains` is typed as Boolean while both engines return
   integer 0/1. Correct signature/overload metadata with dual-engine and static
   regressions; preserve runtime compatibility. Email works with explicit
   integer predicates. See `docs/KUJO_CAPABILITY_GAPS.md`. Missing builtin
   inventories also produce interpreter warnings; no sibling edits are made.
2. **Workcell, P2:** preserve Docker endpoint selection between inspection and
   launch and enforce no-pull policy. This is the previously recorded finding,
   not a new discovery. Verification uses the existing endpoint-pinning wrapper,
   a Colima-visible temporary directory and a clean source snapshot. A private
   host temp mount failed, and a full-history clone timed out; retain those
   unsuccessful preparation receipts separately.
3. **Kujo, reproducibility follow-up:** the separate fuzz workspace has no
   tracked lockfile and the smoke script uses moving `+nightly` resolution.
   This remains true in the inspected sibling HEAD. A repeatable certification
   campaign should pin the toolchain and retain/lock fuzz dependency resolution.
   Email does not require a runtime API change. This campaign retains nightly
   `2026-09-06`, the archived `114a5a9` source and the generated fuzz lockfile
   SHA-256 `7ab6be43981e414bde017e78b87e67f30a778ccd8e2760c9c6b0b5a026b9d0cf`.
   The parent lockfile is `b4704a13620cf8fcc02e0b2f44de8e4bea280462a7d2ff9642f32ebac86281dc`;
   it does not lock the independent fuzz workspace. These are source/provenance
   bounds, not a claim that fuzz binaries match the release executable.

## Historical remaining work classification (2026-09-07)

The September 12 [continuation](quarantine-release-continuation.md) supersedes
the open implementation and sibling follow-ups below. Quarantine release is
implemented, pushed and accepted by uninterrupted verification and 142/142 Eval. These historical
findings are preserved with their original verification scope.

- **P0:** no validated P0 finding in this pass.
- **P1:** certification-sized capacity evidence remains pending; query
  improvements alone do not establish capacity. Final staged verification passes.
  A supported manual reputation-quarantine release workflow is also absent.
  Define its operator authority, exact scope, fresh-state approval, immutable
  audit event and conservative post-release limits before adding it. Automatic
  evaluation must not substitute for that workflow; do not delete snapshot
  history or edit the database to bypass quarantine. This is repository-local
  operational work, not an external account requirement.
- **P2:** the cross-repository follow-ups above; wider history-pagination
  design needs compatibility and workload evidence before changing established
  response contracts.
- **P3 / not worth changing:** speculative micro-optimizations, broad module
  rewrites and tiny duplicate historical badge removal.
- **Needs more evidence:** long-duration production soak, selected external
  storage/PG recovery, public TLS/DNS/PTR/delivery, provider enrollment and
  deployment-host controls. The ten external gates remain explicitly open.

## Verification receipt

All commands run from the relevant Email checkout with explicit runtime paths,
`TOKIO_WORKER_THREADS=2`, and raw output retained under Muzzle. PostgreSQL tests
use the private loopback fixture. Native fuzz source is the archived committed
Kujo `114a5a9`, selected with `KUJO_ROOT`; no dirty sibling source is used for
the final evidence.

| Command | Result / retained output |
|---|---|
| `bash .muzzle/workflows/verify.sh` in frozen `2ceef3d` checkout | Failed at existing crash-fixture accept timeout; later stages did not run; `mega-baseline-isolated-verify.log` |
| `bash tests/repository_hardening.sh` | Pass in both engines; `mega-focused-final.log` |
| `bash tests/migrations.sh` | Pass, rollback and concurrent migrations; `mega-migrations-rerun.log` |
| `python3 tests/query_index_migration.py` | Pass; `query-measurements.json` |
| `bash tests/reputation_observed_integration.sh` | Pass; `mega-quarantine-sqlite.log` |
| `bash tests/postgres_cluster_reputation.sh` | Pass including both-engine stale-write tests; `mega-quarantine-postgres.log` |
| `bash tests/https_service_integration.sh` | Pass; `mega-https-routes-fixed.log` |
| `bash tests/mcp_server_integration.sh` | Pass; `mega-mcp-fixed.log` |
| `kujo run ../eval/main.kujo run eval.repository-hardening.json --output-dir .muzzle/reports/mega-focused-eval --json` | 3/3, zero failed/skipped; focused Eval summary |
| `bash tests/protocol_fuzz_soak.sh` with explicit report path | Pass, 20,500 assertions, five repeats per engine, matching corpus digest |
| `FUZZ_SECONDS=120 bash tests/native_binary_fuzz.sh` with pinned `KUJO_ROOT` | Pass, 5,912 gzip and 7,697 ZIP executions; 120 seconds configured per target |
| `../workcell/bin/workcell run --file workcell.json --repo .muzzle/reports/mega-workcell-source --no-pull --summary` | Pass, 17 invocations, no network, unchanged bounds, cleanup complete |
| `../workcell/bin/workcell verify --run .muzzle/reports/mega-workcell-source/.workcell/runs/wc-3426da377889402eb9efa47a74cb2e37 --json` | Pass, five immutable evidence files verified |
| `kujo run ../fence/fence.kujo -- check --format json` | Pass, 47 modules, 117 imports, zero violations |
| `../spec/scripts/spec validate specs/repository-hardening.spec.json --strict --json` | Pass, zero warnings/errors |
| `bash .muzzle/workflows/verify.sh` with pinned runtime source | Staged pass; retained failed segments plus successful cluster tail |
| Configured Loop Engineering gates | See `.loop-engineering/SUMMARY.md` for the final 16-gate receipt |
| `git diff --check` | Pass in final cluster tail and Loop gate |

The initial unfrozen baseline was stopped before implementation. A later final
attempt was stopped to pin native-fuzz source after unrelated Kujo edits were
observed. The first native-fuzz attempt likewise stopped during compilation;
it is not fuzz evidence. Workcell retained an unavailable host-temp mount and
a full-history clone timeout before the successful clean shallow-source run.
No safety limit, test assertion or timeout was relaxed to obtain a pass.

The pinned final run stopped at the new Python SDK nesting test: Python 3.12
accepts 2,000 nested arrays while Python 3.10 raises `RecursionError`. This was
a test portability defect introduced by the audit, not a production regression.
Commit `6ed49dc` tests the exact parser exception with fault injection and tests
non-object schema rejection separately. Both Python versions pass. The resumed
Linux campaign reruns static checks, the SDK suite and every subsequent Make
test recipe, then the full product Eval, PackWrite and strict Spec. The original
prefix and continuation are retained separately; this is not an uninterrupted
single-command pass. The generated continuation script preserves the Makefile
recipes in `.muzzle/reports/mega-verify-continuation.sh`.

## Historical final verification and provenance (2026-09-07)

Fifteen findings are fixed (six P1, nine P2); MH15 remains open. Full product
Eval passes 140/140 and final focused Eval passes 3/3, zero failed/skipped.
Focused pinned-Linux duration is 142,468 ms. Workcell run
`wc-3426da377889402eb9efa47a74cb2e37` verifies the final implementation,
17 Kujo invocations, four configuration checks and five manifest files;
cleanup completes within the unchanged 300-second limit. Protocol soak passes
20,500 assertions. Native fuzz reports no crash, timeout or OOM artifacts;
6,048 seconds includes 97m10s cold compilation, not 100 minutes of fuzzing.

The continuation exposed post-DATA fixture preparation timing, then an
audit-introduced relay hostname regression: localhost is a supported TLS
hostname, not a qualified mail domain. Commit c8aad0b separates those contracts,
preserves TLS verification, catches invalid IP parsing and prevents shell export
from swallowing scheduler assertion failure. Starting-SHA reproduction:
`.muzzle/logs/mega-host-validation-baseline.log`. Final live PostgreSQL scheduler
and full product Eval pass; failed attempts remain retained.

Exact resumed Make recipes are `.muzzle/reports/mega-verify-continuation.sh`,
`mega-verify-final-tail.sh` and `mega-verify-cluster-tail.sh`. The last runs
remaining PostgreSQL tests, `make eval KUJO="$KUJO"`, `git diff --check`,
`KUJO="$KUJO" ../packwrite/bin/packwrite validate`, and
`KUJO_BIN="$KUJO" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json`.
The [machine receipt](../../evidence/repository-hardening/final-verification.json)
hashes each segment. This is staged coverage, not uninterrupted make verify.

Primary final evidence uses Linux runtime source 114a5a9, SHA-256
`9e67be6b761e33eb30739d7895ff4feb30d6c97ff2a7eca31201417f907ec81c`.
Concurrent sibling work replaced the original macOS binary
`74078102b8da4a994438b361f8fb024c68f78ab3818811d18f237949cc861859`
at 06:49 UTC. Later host tools use an immutable Email-local copy,
`28490aa8367a8ef6d35efac0ae4c352262861f15e82e6e2e36ed6e3cc1c3e51f`;
its source attribution is not independently established. Final product/focused
proof uses pinned Linux; Workcell has separate image provenance. No sibling
source was modified by this task.

The ten external gates remain in [production readiness](../PRODUCTION_READINESS.md).
The supported quarantine-release workflow is an additional repository-local
contract gap. Passing tests and a clean pushed tree do not close these items.

Closeout: all 16 Loop gates pass; overall readiness remains partial. The first
host attempt failed to fork; the next exposed YAML-shell quote preservation and
an invalid new slice status. The documented `completed` status and jq argument
binding fix both gates without weakening them. Failed gate logs are preserved.
Scent packs two selected documents within a 5,000 estimated-token budget
(3,602 estimated tokens), using a bounded local document snapshot. No tokenizer
accuracy or full-repository selection claim is made. The private PostgreSQL
fixture is stopped after verification. Unrelated sibling changes remain untouched.
