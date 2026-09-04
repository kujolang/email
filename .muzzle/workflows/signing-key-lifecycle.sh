#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN
"${KUJO_BIN}" check src/main.kujo
bash tests/unsubscribe_key_rotation.sh
bash tests/webhook_key_rotation.sh
bash tests/webhook_integration.sh
bash tests/migrations.sh
python3 -m json.tool schemas/signing-key.schema.json >/dev/null
python3 -m json.tool schemas/migration-status.schema.json >/dev/null
git diff --check
