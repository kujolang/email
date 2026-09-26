# Source-pinned acceptance continuation — 2026-09-26

Status: **in progress; no production or public-mail certification**.
Email started at `f55e4c5`; provider-document refresh is `ed381e3`.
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
| CAS-01 | P1 correctness | `blob_tenant_ready` exposed a newly created directory before chmod; a filesystem-boundary observer fails deterministically on the old implementation | Stage below the private root, chmod, publish without replacement, remove only the losing empty stage, validate the winner | Fixed in `c778452`; focused tests pass |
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
Its renewed isolated run is pending; the failed receipt remains under Muzzle.

The public JSON/schema/data layout is unchanged. New tenant creation by a
capability-restricted caller now requires filesystem-delete as well as read/write
for atomic rename and empty-stage cleanup; existing-tenant operations do not.
No scheduler/webhook capability grants were broadened. Process termination
before publication may retain an empty `.tenant-*` directory; see the
[storage boundary](../../docs/SECURITY.md#shared-blob-store-trust-boundary).
No performance, capacity or tokenizer improvement is claimed for this fix.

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
The prior receipt in `evidence/quarantine-release/` must not be promoted to this
new runtime without a completed matching campaign.

External commissioning still requires a test domain, provider/SSH alias,
direct/relay route and spending limit. No external gate has been completed.
