#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/abuse_limits.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check src/smtp_server.kujo
"${KUJO_BIN}" run evidence/capability-gaps/sqlite-immediate-transaction-gap.kujo
"${KUJO_BIN}" run --interpreter evidence/capability-gaps/sqlite-immediate-transaction-gap.kujo
KUJO_BIN="${KUJO_BIN}" bash tests/abuse_limits_integration.sh
KUJO_BIN="${KUJO_BIN}" bash tests/migrations.sh
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
for schema in schemas/send-limits.schema.json schemas/send-limit-plan.schema.json schemas/send-limit-receipt.schema.json schemas/send-limit-decisions.schema.json schemas/migration-status.schema.json; do
  python3 -m json.tool "${schema}" >/dev/null
done
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
