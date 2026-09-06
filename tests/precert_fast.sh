#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_dir}"
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
export KUJO="${KUJO_BIN}"
"${KUJO_BIN}" run tests/missing_fields_test.kujo
"${KUJO_BIN}" run --interpreter tests/missing_fields_test.kujo
"${KUJO_BIN}" run tests/core_test.kujo
"${KUJO_BIN}" run --interpreter tests/core_test.kujo
"${KUJO_BIN}" run --interpreter tests/sdk_kujo_test.kujo
bash .muzzle/workflows/precert-sdk.sh
python3 tests/clamd_fixture_framing.py
python3 tests/compact_output.py
python3 tests/fence_coverage.py
python3 tests/https_mutation_admission.py
