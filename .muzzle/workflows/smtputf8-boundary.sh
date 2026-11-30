#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" run tests/inbound_smtp_test.kujo
"${KUJO_BIN}" run --interpreter tests/inbound_smtp_test.kujo
"${KUJO_BIN}" run tests/message_test.kujo
"${KUJO_BIN}" run --interpreter tests/message_test.kujo
python3 tests/message_submit_schema.py
"${KUJO_BIN}" run tests/smtp_test.kujo
"${KUJO_BIN}" run --interpreter tests/smtp_test.kujo
bash tests/inbound_smtp_interop.sh
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
git diff --check
