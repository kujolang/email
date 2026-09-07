#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KUJO="${KUJO_BIN:-${KUJO:-${repo_dir}/../kujo/target/release/kujo}}"
export KUJO_BIN="${KUJO}"
cd "${repo_dir}"
make verify
KUJO="${KUJO}" "${repo_dir}/../packwrite/bin/packwrite" validate
KUJO_BIN="${KUJO_BIN}" "${repo_dir}/../spec/scripts/spec" validate specs/email-v1.spec.json --strict --json
