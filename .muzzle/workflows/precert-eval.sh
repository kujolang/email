#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
export KUJO="${KUJO_BIN}"
"${KUJO_BIN}" run ../eval/main.kujo run eval.precert-hardening.json --output-dir eval_results/precert-hardening --json
