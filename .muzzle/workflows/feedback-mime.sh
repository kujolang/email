#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN

"${KUJO_BIN}" check src/feedback.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" run tests/feedback_test.kujo
"${KUJO_BIN}" run --interpreter tests/feedback_test.kujo
bash tests/feedback_mime_integration.sh
bash tests/feedback_api_integration.sh
bash tests/integration.sh
"${KUJO_BIN}" run tests/mime_test.kujo
python3 tests/mime_interop.py
python3 -m json.tool schemas/feedback-origin.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
git diff --check
