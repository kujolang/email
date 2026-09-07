#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_dir}"
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
for mode in vm interpreter; do
  runtime_args=(run)
  if [[ "${mode}" == interpreter ]]; then runtime_args+=(--interpreter); fi
  for test in reputation auth_policy spf_evaluation feedback unsubscribe sdk_kujo cluster_input_boundaries; do
    "${KUJO_BIN}" "${runtime_args[@]}" "tests/${test}_test.kujo"
  done
done
python3 tests/sqlite_quarantine_snapshot.py
python3 tests/sdk_failure_contract.py
python3 tests/sdk_upload_bound.py
