# Source-pinned acceptance continuation — 2026-09-26

Status: **local acceptance passed; no production or public-mail certification**.
Repository: `kujolang/email`, branch `main`. Starting SHA:
`f55e4c5c697064cb8a9650821130e6834a73b627`; implementation/gate checkpoint:
`72286f5eb473e58ed331542117023f4446079184`. Evidence closeout follows that
checkpoint. Provider-document refresh is `ed381e3`.
Email supplies deterministic submission, delivery, inbound processing and
operator/agent contracts. Important integrations remain Kujo, SQLite,
PostgreSQL, OpenSSL interoperability fixtures and the Spec/Eval/Workcell gates.
No product dependency was added or removed.
The [runtime build](runtime-build.json) identifies Kujo source `3efa60c`, its
archive, Cargo lock, compiler and executable. It was built offline with locked
dependencies, excluding unrelated sibling changes. The [native fuzz setup](native-fuzz.json)
uses the same source. The host binary is not the Linux Workcell binary.

## Baseline and finding

`make verify` with this runtime passed static/unit/integration checks, then
failed product Eval: **141 passed, one failed, zero skipped**. The sole failure
was the shared-CAS eight-writer case, at a worker's `ok` assertion. The original
fixture was deleted, so its error code cannot be recovered. A normal rerun and
160 additional mixed-engine writes passed; they do not erase that failure.

| ID | Priority | Evidence | Action | Status |
| --- | --- | --- | --- | --- |
| CAS-01 | P1 correctness | `blob_tenant_ready` exposed a newly created directory before chmod; a filesystem-boundary observer fails deterministically on the old implementation | Stage below the private root, chmod, publish without replacement, remove only the losing empty stage, validate the winner | Fixed in `c778452`; full and isolated verification pass |
| TEST-01 | P2 diagnostics | Failed CAS fixture was deleted and bare `wait` discarded individual worker statuses | Retain failed fixtures, report stable error code, check every PID | Fixed in `c778452` |
| KUJO-01 | P2 cross-repository reproducibility | Selected `scripts/fuzz_smoke.sh` uses mutable `cargo +nightly`; actual nightly identity retained in fuzz receipt | Reconcile/pin the runtime runner in Kujo; no sibling modification here | Follow-up |
| KUJO-02 | P2 cross-repository contract | Both engines create mode-0755 temporary directories under umask 022 despite the documented private guarantee | Email stages under a private parent and chmods before publication; runtime should enforce/document its creation mode and test consumers | Email mitigated; Kujo follow-up |

CAS-01 is an independently demonstrated legal interleaving, **not proof of the
lost original failure's exact cause**. `tests/blob_directory_publication.sh`
loads the actual module and substitutes only filesystem boundary calls. It
checks visibility before chmod and injects private/unsafe competing winners,
in both engines. It has no sleeps or production test hooks. The final regression
sets a known umask (`99c8373`) so a restrictive caller cannot mask the defect.
The full existing CAS integration passes on both retained and pinned runtimes.

The first renewed Workcell run (`wc-e6b38d09adf2437e9cbe75ff0e2cd42a`)
passed its existing checks but exited 127 because the new Python test driver
was absent from the minimal image. Cleanup completed. Commit `d10e6f0` uses
shell and Kujo for the same regression, without adding image dependencies.
A second run (`wc-9243a85259a54225be811e55ffcdfe08`) exited 4 because the old
Linux binary lacked `create_temp_dir`. Both failed receipts and completed
cleanup are preserved. The replacement Linux binary uses the same immutable
Kujo source as the host; [build provenance](linux-build.json) records its distinct
release settings. The final [Workcell receipt](workcell.json) passes 27 top-level
calls, 14 controlled children and four configuration checks, with network none,
verified integrity, no workspace changes, no output truncation and cleanup
complete. The task-started Colima VM is stopped again. The image archive and
binary remain under Muzzle; completed build intermediates were removed.

The public JSON/schema/data layout is unchanged. New tenant creation by a
capability-restricted caller now requires filesystem-delete as well as read/write
for atomic rename and empty-stage cleanup; existing-tenant operations do not.
No scheduler/webhook capability grants were broadened. Process termination
before publication may retain an empty `.tenant-*` directory; see the
[storage boundary](../../docs/SECURITY.md#shared-blob-store-trust-boundary).
No performance, capacity or tokenizer improvement is claimed for this fix.
No public APIs, CLI response/exit-code contracts, file formats, schemas,
configuration keys or environment variables changed. The restricted-caller
filesystem-delete requirement above is the compatibility exception. No sibling
source was changed; downstream callers using restricted new-tenant creation
must supply that capability.

## Final verification and measured efficiency

[Full verification](verification-final.json) passes `make check`, all unit and
integration tests, 142/142 product Eval and `git diff --check`. Eval duration is
2,116,733 ms; this is a verification duration, not a runtime benchmark.
The six publication-boundary cases pass in both retained and pinned runtime
builds. An additional 160 mixed-engine writes across 20 new tenants (eight
writers each, 4 MiB content) succeeded with no staging residue. The original
single failure is retained, not reclassified as proof of CAS-01's exact cause.
Final Eval includes protocol/parser fuzz, deterministic repeatability, independent
MIME/DKIM interoperability, tenant/auth/open-relay negatives and real inbound,
outbound-ambiguity and PostgreSQL process-kill recovery. Native gzip/ZIP fuzz
also passes; the separate warm-up receipt records 3,669 executions.
Four strict Specs, PackWrite and Fence pass; configured Loop gates are recorded
in [the final Loop summary](../../.loop-engineering/SUMMARY.md).
Security evidence is bounded manual review and regression coverage;
deep-security-scan remains skipped, with no exhaustive-security claim.

The [paired performance receipt](performance.json) uses identical Email code,
the same macOS host, eight messages per surface and concurrency two, executed
sequentially on September 26 with Colima stopped. The September 5 date inside
the reports is the fixed fixture clock. One sample per binary is insufficient
to establish a statistical improvement or regression. The retained binary's
source is unknown, so these numbers compare runtime/builds, not this CAS fix.

| Measurement | Retained runtime | Source-pinned runtime |
| --- | ---: | ---: |
| HTTPS accepted/second | 0.540 | 0.458 |
| HTTPS p95 ms | 4,017.924 | 4,702.063 |
| SMTP accepted/second | 9.916 | 11.697 |
| Queue transition pairs/second | 0.326 | 0.381 |
| HTTPS peak server RSS KiB | 175,788 | 183,172 |
| SMTP peak server RSS KiB | 102,672 | 107,120 |
| API + SMTP errors | 0 | 0 |

HTTPS is slower and RSS higher in this pair; no overall speedup is claimed.
Production capacity and a repeatable explanation of runtime differences need
further measurement. Handoff context is 1,767 bytes versus the prior 1,692,
within the unchanged 2,048-byte gate; this is not a token reduction. Detailed
evidence remains outside normal agent context. No dependency was added.

## Remaining work

- P0/P1 repository-local fixes: no currently validated unfixed defect from this
  bounded continuation. This is not a guarantee of defect absence.
- P2 cross-repository: KUJO-01 and KUJO-02 above remain open; inspected current
  Kujo `9d3c6ed` still contains both behaviors. Email acceptance does not require
  changing that moving checkout: it pins its compiler evidence and mitigates
  temporary-directory mode before publication. Runtime consumers should be
  reviewed before claiming the primitive itself is private.
- Needs more evidence: repeated profiling of the mixed performance results,
  public-host capacity, Yahoo's rate-limited requirements refresh and all ten
  external certification gates. No P3 cosmetic work is proposed.

SignalBox deduplication found no matching runtime finding. Confirmed records:
`cap_0c7b1135-201e-46d1-9880-e401ac4bba96` (directory mode),
`sig_2b49b146-3920-4568-bdb3-175fd7671f8c` (human review), and
`cap_1107e76c-1154-4726-92e5-c4db7be63934` (nightly selector). Exact-ID and
concept retrieval passed. Completed work and routine verification were rejected
as capture candidates; the pre-existing host finding was not duplicated.

## Preserved baseline

Raw artifacts remain local under Muzzle; hashes permit exact retrieval checks.

| Artifact | SHA-256 |
| --- | --- |
| `.muzzle/logs/certification-20260926-verify.log` | `1274d93ab6379050d22c5d74fa9caedae97f886132848eb80e3de252c89b4fde` |
| `.muzzle/reports/certification-20260926/baseline-summary.json` | `d6b93c20570587113452f7c5ebc92d7ccffc572805c81b0be107848887423d58` |
| `.muzzle/reports/certification-20260926/baseline-last_run.json` | `c05efb0b6e86aa72de3a9582b84427705ff648e1edd35b461d8050748c6a2b3e` |
| `.muzzle/logs/certification-20260926-directory-before.log` | `1af5235f2e66937cc4e9e9da7a131cb281c110bdec4de043a75f397f958baaf4` |

Commands: `KUJO_BIN=<runtime> sh tests/blob_directory_publication.sh`
and `KUJO_BIN=<runtime> bash tests/shared_blob_store.sh` pass on both binaries.
Full verification uses the retained
`.muzzle/reports/certification-20260926/verify-final.sh` runner and separate log.
The prior receipt is preserved as
`evidence/quarantine-release/acceptance-20260926-retained-runtime.json`; the
renewed `acceptance.json` binds the passing campaign and current inputs.

Exact gate commands (with `KUJO_BIN`/`KUJO` pointing to the host binary in
`runtime-build.json`) are `../spec/scripts/spec validate <spec> --strict --json`
for `specs/{email-v1,quarantine-release,sdk-boundary-hardening,scheduler-finite-budget}.spec.json`,
`../packwrite/bin/packwrite validate`, and `python3 tests/quarantine_release_evidence.py`.
Performance commands and the full verification environment are in their linked
receipts. Muzzle retains complete successful and failed output; normal discovery
uses these concise receipts rather than raw Eval JSON.

External commissioning still requires a test domain, provider/SSH alias,
direct/relay route and spending limit. No external gate has been completed.
