#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check tests/migration_legacy_probe.kujo
bash tests/migrations.sh
python3 -m json.tool schemas/migration-status.schema.json >/dev/null
git diff --check
