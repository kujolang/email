#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
python3 tests/https_mutation_admission.py
