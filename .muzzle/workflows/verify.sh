#!/usr/bin/env bash
set -euo pipefail
export KUJO=/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/release/kujo
export KUJO_BIN="${KUJO}"
make check
make test
make eval
KUJO="${KUJO}" /Users/robertdevore/.local/bin/packwrite validate
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
