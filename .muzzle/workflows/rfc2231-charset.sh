#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN

"${KUJO_BIN}" check src/imf.kujo
"${KUJO_BIN}" check src/mime.kujo
"${KUJO_BIN}" run evidence/capability-gaps/charset-decode-gap.kujo
"${KUJO_BIN}" run evidence/capability-gaps/charset-decode-gap.kujo --interpreter
"${KUJO_BIN}" run tests/imf_test.kujo
"${KUJO_BIN}" run tests/imf_test.kujo --interpreter
"${KUJO_BIN}" run tests/mime_test.kujo
"${KUJO_BIN}" run tests/mime_test.kujo --interpreter
python3 tests/imf_interop.py
python3 tests/imf_outbound_interop.py
python3 tests/mime_interop.py
bash tests/mime_transfer_decode.sh
bash tests/inbound_mime_policy.sh
bash tests/feedback_mime_integration.sh
python3 -m json.tool schemas/imf.schema.json >/dev/null
python3 -m json.tool schemas/mime-message.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
