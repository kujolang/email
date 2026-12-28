# Local verification

Run from the checkout being tested. Set `KUJO_BIN` to the selected Kujo
executable and record its SHA-256; a version string alone does not identify a
patched build. See [runtime requirements](KUJO_CAPABILITY_GAPS.md). Use an
explicit `KUJO_ROOT` snapshot when running native fuzzing so concurrent work in
the sibling runtime cannot change the tested source.

## Preview runtime and clean install

CI runs `make check test` on Linux with the published Kujo 1.11.0 binary,
Python 3.10 or newer, Node from `.nvmrc` and local PostgreSQL fixtures.
The Kujo message tests exercise normalization and policy in both engines.
The declared Draft 2020-12 wire schema is checked separately using Python
`jsonschema`, which also validates the schema itself.

From a committed candidate, point the clean-install check at a Kennel 1.2.1
source checkout:

```bash
KENNEL_ROOT=/absolute/path/to/kennel KUJO_BIN="$(command -v kujo)" \
  bash tests/kennel_preview_install.sh
```

The check builds the commit with Kennel's registry packager and extracts the
verified archive in an empty directory. It initializes fresh local state and
checks migration status, MCP self-check, and Doctor discovery. The test tag and
fixture metadata are local to a temporary clone. The CI workflow has read-only
repository permissions.

## Full preview verification on Linux

Run **Email preview verification** manually with the **full** option enabled
on the candidate branch. This uses the same published runtime, disposable
PostgreSQL and clean Kennel install as push CI. It also fetches pinned Kujo,
Eval, PackWrite and Spec sources and prepares both native fuzz targets before
running the full workflow below. The cold build and timed Eval share the same
Cargo target directory. The runner logs the nightly version and fuzz lockfile
digest. The standard push check remains a shorter local-preview gate.

## Cold native-fuzz setup

The product Eval includes two native decompression targets with a 900-second
case deadline. `FUZZ_SECONDS` limits each fuzz target's execution, not Cargo
compilation. A cold instrumented runtime build can take longer than that case
deadline on a constrained development machine. Prepare and verify it separately
before the complete suite; keep any build failure visible rather than increasing
the Eval deadline or skipping the case.

For Kujo 1.11.0 use a fresh, disposable archive of commit
`82c79a67849d8b8c1ddf6998df3a64dea2c7aadc`. Run the preparation script once
per archive. It adds a Cargo configuration inside that snapshot so the separate
fuzz workspace uses the runtime's vendored globset, ignore and walkdir APIs.
The script refuses a Git checkout or an existing config.toml.

```bash
set -e
export KUJO_BIN=/absolute/path/to/verified/kujo
export KUJO_ROOT=/absolute/path/to/pinned/kujo-source
bash tests/prepare_fuzz_snapshot.sh "$KUJO_ROOT"
export CARGO_TARGET_DIR="$PWD/.muzzle/reports/native-fuzz-target"
export CARGO_BUILD_JOBS=2
mkdir -p .muzzle/logs
"$KUJO_ROOT/scripts/fuzz_smoke.sh" --check-prereqs
FUZZ_SECONDS=10 bash tests/native_binary_fuzz.sh > .muzzle/logs/native-fuzz-setup.log 2>&1
bash .muzzle/workflows/verify.sh > .muzzle/logs/verify.log 2>&1
```

The preflight checks Cargo, Rustup, the nightly toolchain, cargo-fuzz and the
platform C++ compiler. Preserve the runtime source commit, generated
`fuzz/Cargo.lock`, toolchain versions and raw output with the run. The local
campaigns do not certify Internet delivery. Build setup and test execution are
separate evidence; a warmed-cache pass is not a cold-build timing guarantee.

## Focused checks and final acceptance

Use the same exported runtime for focused work:

```bash
bash tests/sdk_clients_test.sh
bash tests/sdk_packaging.sh
bash tests/scheduler_service.sh
sh tests/scheduler_restart.sh
bash tests/delivery_ambiguity_campaign.sh
```

The full workflow runs `make verify` (static checks, unit/integration tests,
product Eval and whitespace checks), PackWrite validation and strict product
Spec validation. PostgreSQL and protocol tests use disposable fixture state;
do not substitute production credentials. Separate Loop gates validate slice
Specs and retained acceptance evidence. Workcell provides the network-disabled
hostile-fixture boundary; ordinary host Eval is not a sandbox.

Read [acceptance maintenance](../evidence/quarantine-release/README.md) before
renewing evidence. Preserve dated failed attempts, run affected checks and bind
the actual verified inputs. Never refresh hashes alone. The current
[production assessment](PRODUCTION_READINESS.md) remains authoritative for
external gates and capacity limitations.
