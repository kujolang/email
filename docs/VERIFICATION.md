# Local verification

Run from the checkout being tested. Set `KUJO_BIN` to the selected Kujo
executable and record its SHA-256; a version string alone does not identify a
patched build. See [runtime requirements](KUJO_CAPABILITY_GAPS.md). Use an
explicit `KUJO_ROOT` snapshot when running native fuzzing so concurrent work in
the sibling runtime cannot change the tested source.

## Cold native-fuzz setup

The product Eval includes two native decompression targets with a 900-second
case deadline. `FUZZ_SECONDS` limits each fuzz target's execution, not Cargo
compilation. A cold instrumented runtime build can take longer than that case
deadline on a constrained development machine. Prepare and verify it separately
before the complete suite; keep any build failure visible rather than increasing
the Eval deadline or skipping the case.

After selecting the executable and source snapshot:

```bash
set -e
export KUJO_BIN=/absolute/path/to/verified/kujo
export KUJO_ROOT=/absolute/path/to/pinned/kujo-source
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
