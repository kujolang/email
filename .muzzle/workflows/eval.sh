#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KUJO="${KUJO_BIN:-${KUJO:-${repo_dir}/../kujo/target/release/kujo}}"
export KUJO_BIN="${KUJO}"
make eval
