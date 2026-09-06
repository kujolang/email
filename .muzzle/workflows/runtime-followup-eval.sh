#!/usr/bin/env bash
set -euo pipefail
export KUJO_BIN="${KUJO_BIN:-../kujo/target/release/kujo}"
export KUJO="${KUJO_BIN}"
"${KUJO_BIN}" run ../eval/main.kujo run eval.runtime-followup.json --output-dir eval_results/runtime-followup --json
