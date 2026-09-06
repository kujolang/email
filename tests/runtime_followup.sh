#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_dir}"
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT
for mode in vm interpreter; do
  runtime_args=(run)
  if [[ "${mode}" == interpreter ]]; then runtime_args+=(--interpreter); fi
  "${KUJO_BIN}" "${runtime_args[@]}" tests/sdk_kujo_test.kujo
  "${KUJO_BIN}" "${runtime_args[@]}" tests/dns_provider_test.kujo
  "${KUJO_BIN}" "${runtime_args[@]}" tests/routing_test.kujo
  KUJO_EMAIL_BLOB_TEST_ROOT="${fixture_dir}/${mode}" "${KUJO_BIN}" "${runtime_args[@]}" tests/blob_store_unit.kujo
  KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_S3_FIXTURE=1 KUJO_EMAIL_SCOPE_FIXTURE_ROOT="${fixture_dir}/${mode}" "${KUJO_BIN}" "${runtime_args[@]}" tests/s3_fixture_scope_test.kujo
done
python3 tests/routing_acceptance_interop.py
python3 tests/dkim_oversigning_interop.py
