# Repository hardening — 2026-09-07

Implementation starts at `2ceef3db7c680180cc740ede3a3c2b20d5a0c30e`.
The detailed [audit report](../../docs/audits/repository-hardening.md) separates
reproductions, measured changes, completed verification and remaining work.
External certification is excluded.

Final [closeout](closeout.json) and [memory consolidation](memory.md) record
16 passing Loop gates, bounded context packaging and verified Strata/SignalBox IDs.

Implementation commits:

- `696bb4f`: SDK error projection, trace identifiers and FIFO handling.
- `73f3455`: transactional migration 40 and indexed queue/event queries.
- `b5987ad`: quarantine persistence, typed predicates, HTTPS/MCP boundaries,
  regression tests and portable verification discovery.
- `f23348c`: bound Python file streams to their admitted length and tighten
  regression-fixture consistency and receipt accuracy.
- `9ae368b`: enforce current quarantine across applicable policy scopes in
  SQLite and PostgreSQL; superseded by the retained-quarantine rule in 92dd6a0.
- `fe14304`: export the selected service entry path and verify workers from
  an unrelated caller directory containing a sentinel implementation.
- `c5e00d2`: start crash listeners after preparation and emit diagnostics when
  the original crash-boundary deadline fails.
- `6ed49dc`: make the new recursion-error regression independent of Python
  decoder nesting limits; retain exact error-code assertions.
- `652047b`: distinguish VM startup from connected SMTP work in the crash
  fixture, preserving its existing phase deadlines and recovery assertions.

## Reproductions

- An existing quarantine plus moderate negative signals became `DEGRADED`,
  with manual release false and delivery allowed, in both runtime engines.
  Raw: `.muzzle/logs/mega-reputation-baseline-{vm,interpreter}.json`.
- Kujo string `contains` returns integer 0/1, while array membership returns
  Boolean. The string signature is incorrectly advertised as Boolean in the
  runtime type checker. Raw: `.muzzle/reports/mega-contains-probe.kujo`.
- The new independent HTTPS trace request fails on the frozen starting code
  with `EMAIL_API_ROUTE_UNKNOWN`. Raw:
  `.muzzle/logs/mega-https-frozen-regression.log`. The earlier attempted
  reproduction ran from the current checkout; the old launcher failed to export
  its entry path, so child workers selected the current implementation from
  the caller's directory. That pass is not baseline evidence.
- The exported cluster submission wrapper indexes a non-object before
  validation. Running its starting implementation with the new null-input
  regression fails at `cluster_submission_accept` with `Invalid index operation`.
  Raw: `.muzzle/logs/mega-cluster-baseline-regression.log`.
- Python FIFO upload blocks without a writer; malformed response fields raise
  `AttributeError`; unsafe trace IDs alter the requested path. Raw:
  `.muzzle/reports/mega-sdk-baseline.json`.
- Python's actual HTTP framing sends 13 bytes from a growing body despite
  `Content-Length: 7`; the fixed transport sends exactly seven and rejects
  truncation. Raw: `.muzzle/reports/mega-sdk-upload-bound-baseline.json` and
  `.muzzle/logs/mega-sdk-upload-bound.log`.
- A healthy provider-specific snapshot allowed delivery after a domain-wide
  quarantine. Raw: `.muzzle/logs/mega-global-quarantine-baseline.json`.
- The frozen full baseline failed when its SMTP fixture's accept deadline
  expired during preparation, before the worker connected. Raw:
  `.muzzle/logs/mega-baseline-isolated-verify.log`. Later baseline stages were
  not executed; the historical 137-case pass is not a fresh baseline pass.

## Measured effects

[Query measurements](query-measurements.json) use the same populated SQLite
database before and after the actual version-40 CLI migration. They retain
query plans, all timing samples, result hashes, deterministic VM-work bounds,
rollback/concurrent-start checks and CAS metadata preservation. They measure
warm-cache SQL execution, not email throughput or production capacity.

[SDK error projection](sdk-error-projection.json) measures exception-message
bytes while checking the full response remains available. No tokenizer-based
token claim is made.

## Verification provenance

Final staged verification passes: 140/140 product Eval and 3/3 focused, zero
failed/skipped. See [final verification](final-verification.json),
[Workcell](workcell.json), [protocol fuzz](protocol-fuzz.json) and
[native fuzz](native-fuzz.json). Failed attempts remain separate from passes.
Final implementation: c8aad0b744d7b40816e5b0aa1774e54de0c76b1d.

Later commits: d8d3a55 shares phase-aware crash synchronization; 92dd6a0 keeps
applicable quarantine binding across timestamp ties, clock regression and
historical automatic bypasses; 017616f adds PostgreSQL ordering to product Eval;
c8aad0b preserves relay hostname contracts and structured invalid-IP errors.
No supported authorized quarantine-release command exists.

Primary final evidence uses Linux runtime source 114a5a9, SHA-256
`9e67be6b761e33eb30739d7895ff4feb30d6c97ff2a7eca31201417f907ec81c`.
Concurrent sibling work replaced the macOS executable during the campaign;
later host runs are supplemental. The audit records runtime, fuzz dependency,
failed baseline and staged-verification limitations. No sibling edits included.
