#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN

"${KUJO_BIN}" check src/provider_feedback.kujo
"${KUJO_BIN}" check src/scheduler.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" run tests/provider_feedback_test.kujo
"${KUJO_BIN}" run --interpreter tests/provider_feedback_test.kujo
bash tests/provider_feedback_integration.sh
bash tests/provider_reporter_integration.sh
bash tests/migrations.sh
python3 -m json.tool schemas/provider-integration.schema.json >/dev/null
python3 -m json.tool schemas/provider-reporter.schema.json >/dev/null
python3 -m json.tool schemas/provider-report-origin.schema.json >/dev/null
python3 -m json.tool schemas/microsoft-snds.schema.json >/dev/null
python3 -m json.tool schemas/migration-status.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
