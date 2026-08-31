#!/usr/bin/env bash
set -euo pipefail
make check
make test
make eval
KUJO=/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/release/kujo /Users/robertdevore/.local/bin/packwrite validate
KUJO_BIN=/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/release/kujo /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json

