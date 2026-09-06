#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
make check unit KUJO="${KUJO_BIN}"
"${KUJO_BIN}" run --interpreter tests/missing_fields_test.kujo
"${KUJO_BIN}" run --interpreter tests/core_test.kujo
# Injected callback transports remain interpreter-only: see KUJO_CAPABILITY_GAPS.md.
# The existing live SDK integration exercises the default network transport in VM.
"${KUJO_BIN}" run --interpreter tests/sdk_kujo_test.kujo
bash tests/integration.sh
bash tests/https_service_integration.sh
bash tests/https_service_security_integration.sh
python3 tests/https_mutation_admission.py
python3 tests/compact_output.py
"${KUJO_BIN}" run ../fence/fence.kujo -- check --format json
