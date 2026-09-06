#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KUJO="${KUJO_BIN:-${KUJO:-${repo_dir}/../kujo/target/release/kujo}}"
export KUJO_BIN="${KUJO}"
make verify
KUJO="${KUJO}" /Users/robertdevore/.local/bin/packwrite validate
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
