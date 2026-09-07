# Runtime, isolation and hardening follow-up — 2026-09-06

Status: implementation and uninterrupted repository verification passed at
`d85a5ff`; refreshed focused Eval passes 3/3 and Loop gates pass 15/15. This record supersedes
earlier open items only where a completed verification result is linked below.
No external production gate has been closed by this work.

[Agent-output measurements](agent-output.json) record exact compact JSON byte
budgets, the condensed readiness document and removal of recursive tracked
patch growth. The [Scent sample](context-pack.json) records estimated tokens
for its selected context only; it is not a complete final handoff.

The refreshed follow-up Eval passes 3/3 after the final repository campaign;
receipts are in `eval_results/runtime-followup/`, with raw output in
`.muzzle/logs/followup-runtime-eval-closeout.log`. It rechecks both engines,
independent SMTP/DKIM oracles, DNS target binding and compact output parity.

All 15 configured Loop gates pass; the original Linux harness could not commit
because that guest has no Git author identity. The configured host performs
the evidence commit/push. Raw failed-commit output and the original generated
summary remain under Muzzle; the current Loop summary separates this resolved
closeout issue from the ten open external gates. Fence also passes 47 files and
117 imports with zero violations, warnings or skips.

## Findings ledger

| ID | Severity / confidence | Contract and failure path | Disposition |
|---|---|---|---|
| PH-08 | High / reproduced | VM callback passed into an imported function silently returned zero. Async callback dictionaries also failed after interpreter await. | Kujo `c3522a8` pushed; eight callback/native-byte contracts pass on Linux and macOS across both engines. |
| RF-01 | High / reproduced | DNS deletion opt-in selected another domain's managed DKIM record and a PTR observation. | Restrict stale deletion to a TXT selector directly under the requested domain's DKIM namespace; independently refuse PTR mutations. |
| RF-02 | High / source-confirmed and regression-tested | DNS approval omitted tenant/zone/profile identity; fixture receipts shared the live replay namespace. | Bind plan and receipt identities to the target; validate context before replay; additive plan metadata. Unit and CLI fixture regressions pass. |
| RF-03 | Medium / reproduced in unit fixture | Equal DNS observation sort keys omitted TTL, priority, proxy and ownership metadata, leaving conflicting observations dependent on input order. Record IDs were copied into URL paths without a character allowlist. | Canonical full-observation ordering and independent provider identifier validation. |
| RF-04 | Performance / paired measurement | UTF-8 byte counting allocated and scanned a full Base64 representation. | Native primitive adopted after runtime push; paired local median falls from 1,633.118 ms to 143.408 ms for the same 64 calls and exact byte totals. |
| RF-05 | Performance / source-supported | Captured interpreter calls cloned the caller environment merely to restore it later. | Move/restore the caller environment while preserving captured snapshots. The bundled paired profile improves; an isolated speedup attributable only to this change is not established. |
| RF-06 | High / reproduced | An unexpected pre-DATA 220 response was treated as delivered; an unexpected post-DATA reply could select another route before quarantine. | Completion requires the final acceptance stage. Ambiguous post-DATA replies quarantine without fallback. Eight independent loopback SMTP sessions pass across VM/interpreter. |
| RF-07 | Medium / reproduced | Filesystem and S3 byte writers counted Unicode characters in string input, then compared that count with stored octets. `é😀` failed filesystem integrity validation. | Exact native byte counts adopted; filesystem string/octet identity and round-trip tests pass. The S3-specific Eval passes 7/7, including Unicode/SigV4 interoperability and PostgreSQL lifecycle recovery. External vendor certification remains open. |
| RF-08 | Low / hardening | Explicit S3 fixture gates still allowed arbitrary endpoint authorities. | Configuration now requires a literal IPv4/IPv6 loopback endpoint and bounded port; eight configuration-only checks pass without network access. |
| RF-09 | Medium / source-confirmed and independently tested | DKIM verifier rejected absent/oversigned header names and other DKIM signature headers, rejecting valid protective signatures. | RFC 6376 header selection corrected; sixteen OpenSSL-generated cases pass across both engines, including insertion negatives and a cryptographically valid signature lacking mandatory From. |
| RF-10 | Low / reproduced test portability | Database DR fixture hard-coded Homebrew paths; BSD `stat` usage broke Linux metadata assertions; PostgreSQL TLS inherited an unwritable shared socket directory. | Discover exact PostgreSQL tools, use the shared `os.lstat` helper and isolate fixture sockets. Exact permission/size assertions and TLS rejection checks remain intact. The remaining-tests sweep passes through database disaster recovery. |
| RF-11 | Low / reproduced test-contract mismatch | Inbound DMARC integration asserted an internal parser code absent from the persisted ingestion response. | Assert successful insertion, report RFC/type/domain and non-suppression using parsed JSON; preserve authentication, database-state and unsafe-source negatives. |
| RF-12 | Low / reproduced evidence growth | Loop redirected `git diff` into a tracked patch, causing later evidence to include its own predecessor. The tracked artifact reached 8,981,878 bytes. | Stop tracking generated iteration patches; retain raw patches locally and keep compact gate logs in Git. The next Loop run verifies the exclusion. |
| RF-13 | Low / reproduced fixture failure | Four healthy webhook child processes exceeded the fixture's five-second deadline; cleanup omitted the initial result and failure code. | Use the production default 30-second deadline for this healthy concurrent-delivery case, assert zero failures, and retain safe heartbeat diagnostics. Four signed unique deliveries, actual overlap and killed-child recovery remain required. Production deadlines are unchanged. |
| RF-14 | Low / reproduced fixture timing | Cluster scheduler setup consumed about 40 seconds of a 60-second SMTP listener acceptance window before the scheduler even started. The listener exited and the worker recorded SMTP_CONNECT_FAILED. | A bounded setup-ready barrier starts the acceptance window after control publication and submission. The 60-second accept and five-second SMTP deadlines remain intact. Real TLS regression cases verify delayed readiness and bounded missing readiness. |
| RF-15 | Low / reproduced fixture startup | The inbound process-kill client's ten-second startup loop expired before the listener accepted connections; a traced repeat reproduced this in the interrupted-body case. | Use the same bounded monotonic 60-second listener startup window as other SMTP fixtures and wait for the live client marker. Protocol deadlines and all 20 crash/quarantine assertions remain intact; the corrected two-case run passes. |
| RF-16 | Low / reproduced fixture readiness race | HTTPS fixtures treated a retained RUNNING database row as readiness of a replacement listener. Forced port reuse reproduced premature drain and HTTPS_SERVICE_DRAINED instead of a completed drain. | Require both the current process's listening socket and its RUNNING control row, bounded at 60 seconds. Deliberate port reuse is now a regression in the full security integration; corrected drain/resume and crash recovery pass. |

[Manual review scope and limits](review.md) records the reviewed boundaries,
test entry points and standards checks.

The permissive case-folded message-kind authentication candidate was rejected:
the submission normalization path denies noncanonical bulk kinds before queue
acceptance. It is not counted as a validated authorization defect.

## Evidence rules

[Byte-count measurements](byte-length-pairs.json) use the same pinned runtime
binary, input and iteration count. The median reduction is 91.2%, about 11.4×.
Background compilation was active. This is a narrow allocation/counting
comparison, not a throughput, latency-SLO or production-capacity result.

Runtime regression results before the unrelated release-history rebase:
842 library tests passed, seven ignored; 86 native security-boundary tests
passed; 11 runtime-security, 105 parity, five standard-library inventory and
two policy-contract tests passed. The private-spool fixture initially inherited
an unsafe Linux directory mode. Kujo `114a5a9` makes that fixture private;
the corrected source was compiled and all 86 boundary tests passed. Rebased
runtime builds and the final Email campaign are tracked separately below.

Raw build, test and profile output lives under `.muzzle/logs` and
`.muzzle/reports`. Cancelled and superseded builds are not passing tests.
The superseded 8,981,878-byte Loop patch is retained at
`.muzzle/reports/followup-loop-self-diff-archive.patch`, SHA-256
`b16820124cc5c74387ddfb2bb44e1817f9380d04180f8e842b7ff9e43f93e9a2`,
and in Git at `88ed3f2:.loop-engineering/iterations/001/diff.patch`.
Generated iteration patches remain local evidence and are now ignored, so
they cannot recursively enter subsequent committed diffs.
The initial eight-message load run overlapped runtime compilation; it cannot
establish an uncontended capacity baseline. Linux debug and macOS release
measurements must never be compared as a before/after pair.

The first restored Workcell attempt failed because workload environment
sanitization dropped the Docker endpoint selection. A local Docker wrapper
pinned the existing Colima socket and forced `run --pull=never`. The subsequent
isolated workload passed at Email `89524b0`, using the previously cached Linux
runtime image: run `wc-57e0e1db798b4940ad5e9af6b1fba063`, 2,159 assertions,
exit zero, verification true, cleanup complete and receipt integrity pass.
That early pass is superseded by [the current Workcell receipt](workcell.json):
`wc-e28295137c614f6c9fee1f1fc8495cd0` passes at Email `01974a5` with the Linux
runtime from Kujo `114a5a9`. All eleven untrusted Kujo invocations and four
configuration checks complete; network is disabled, the root filesystem is
read-only, capabilities are dropped, receipt integrity passes and cleanup
completes. The host wrapper is `.muzzle/reports/workcell-bin/docker`; it pins
the existing Colima socket and refuses image pulls. The underlying Workcell
endpoint-sanitization issue remains outside the Email/Kujo changes.

The final rebased macOS release build passes in 49m44s. Its SHA-256 is
`74078102b8da4a994438b361f8fb024c68f78ab3818811d18f237949cc861859`;
all eight callback/native-byte contracts pass again against that exact binary.
Focused follow-up Eval passes 3/3 with no skips on the final Linux runtime,
including all sixteen OpenSSL oracle cases, DNS CLI approval/replay negatives
and exact compact-output budgets. Raw output:
`.muzzle/logs/followup-runtime-eval-final-linux.log`; the workflow ran directly
with full output preserved under Muzzle. Receipt commit: `88ed3f2`.
The earlier wrapped pass remains at Muzzle run
`runtime-followup-eval-1788718542336-ae729e69f8f340b08c03598bdcb3b16d`.

The S3-specific Eval passes 7/7 on the optimized Linux runtime, with zero
skips. Receipts are in `eval_results/runtime-followup-s3/`; full output is
`.muzzle/logs/followup-linux-s3-eval.log`. This is loopback fixture and local
PostgreSQL evidence, not selected-vendor certification.

The fresh parser soak passes 20,500 assertions, five runs per engine, with
digest `8733e1d78309f50c017a7a56b7534ca4634f1b7bf9bcba14fa355ecf91987e93`.
Raw Muzzle run: `protocol-fuzz-soak-1788717580925-a81843068e60486183d1cfb1e8885cc4`.

The [fresh native campaign](native-fuzz.json) runs bounded gzip and single-file
ZIP for 120 seconds each, with no crash, timeout or OOM artifacts. Muzzle run
`native-binary-fuzz-1788720497405-675a92a9e0174885b879a63d1f971c6b`
passes. The earlier 30-minute attempt timed out compiling the instrumented
runtime; compilation was then completed separately before this timed campaign.
Build output is `.muzzle/logs/followup-native-fuzz-build.log`.

## Paired local end-to-end measurements

[Full paired measurements and provenance](performance-pair.json) use the same
macOS host, identical eight-message/concurrency-four harness and
`TOKIO_WORKER_THREADS=2`. Before uses Email `89524b0` and the retained old
runtime; after uses Email `9526462` and the final rebased runtime. Both finish
with zero request errors. Linux verification was active; this is one small
contended comparison, not a sustained SLO or production-capacity result.

| Metric | Before | After |
|---|---:|---:|
| HTTPS accepted messages/s | 0.416 | 0.473 |
| HTTPS p95 milliseconds | 16,716.294 | 12,397.479 |
| SMTP messages/s | 1.319 | 1.610 |
| Queue transition pairs/s | 0.309 | 0.356 |

Actual wall-clock start/end timestamps are in the paired wrapper. The nested
legacy performance report's `measured_at` is its fixed fixture clock, not the
actual execution date. No comparison between Linux debug and macOS release
numbers is used. The historical 64-message sustained baseline remains separate.

## Final verification attempts

The [final uninterrupted verification](final-verification.json) passes at Email
`d85a5ff`: `make check`, all unit/integration tests, [137/137 product Eval](product-eval-summary.json),
`git diff --check`, PackWrite and strict product Spec. It finishes at
2026-09-07T03:24:07Z (2026-09-06 local time). Raw output and its SHA-256 are in
the receipt. The original runner sampled current runtime Git HEAD; the derived
receipt identifies the tested binary's actual build source `114a5a9` separately.
The newer checkout `9cedbf2` contains only documentation/test changes and was
used for the fresh native fuzz build. No external certification is implied.

The optimized Linux runtime build passes, with all eight callback/native-byte
contracts passing against SHA-256
`9e67be6b761e33eb30739d7895ff4feb30d6c97ff2a7eca31201417f907ec81c`.
[Build provenance](runtime-builds.json) records the compiler profile and raw
logs. The remaining-tests sweep passes after fixture portability corrections;
that resumed coverage is not an uninterrupted repository-wide pass.
[Unsuccessful attempts](verification-attempts.json) remain explicit. The passing
uninterrupted campaign above supersedes them without reclassifying their outcomes.

The `197ca29` uninterrupted run passes `make check` and all `make test`
integrations, then fails product Eval with 134 passes, three failures and zero
skips. The failures are recorded in `verification-attempts.json`: an intermittent
HTTPS assertion after TLS checks, a native-fuzz rebuild timeout, and the
reproduced RF-15 startup failure. Four traced HTTPS repeats pass; exact assertion
diagnostics have been added before further Eval verification. These repeats do
not erase the original failure. Forced port reuse then reproduced RF-16:
`.muzzle/logs/followup-https-port-reuse.log` records the failed drain assertion
and the retained fixture contains `HTTPS_SERVICE_DRAINED`. The corrected test
passes in `.muzzle/logs/followup-https-port-reuse-fixed.log`, with intentional
port reuse and PID-specific listener readiness. The instrumented runtime rebuild
also passes in `.muzzle/logs/followup-linux-fuzz-rebuild-targets.log` before the
next complete verification attempt.

The open-relay integration completed all 44 assertions, but an elapsed-time
observation already exceeded its old aggregate Eval allowance of 180 seconds
(`ps` reported 4m06s while the script was still active). That one Eval allowance
is now bounded at 600 seconds. This changes the test campaign's execution budget,
not SMTP deadlines, readiness assertions or a production performance target.
The loopback-only setup-barrier regression is also part of the existing SMTP
concurrency Eval check; the product suite still contains 137 checks.

Multiple host verification attempts failed with process-exhaustion errors. The
desktop Codex parent temporarily accumulated over 1,500 unreaped children;
these attempts are not passes. Muzzle also failed while summarizing the errors,
so the launch logs remain necessary evidence. Final verification moved to the
existing Ubuntu Colima VM with local test dependencies and a private,
loopback-only PostgreSQL fixture. `TOKIO_WORKER_THREADS=2` is retained as test
environment metadata, not presented as a production tuning recommendation.
