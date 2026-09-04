#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN

"${KUJO_BIN}" check src/mime.kujo
"${KUJO_BIN}" run evidence/capability-gaps/charset-file-range-gap.kujo -- tests/fixtures/latin1_qp_body.txt
"${KUJO_BIN}" run --interpreter evidence/capability-gaps/charset-file-range-gap.kujo -- tests/fixtures/latin1_qp_body.txt
bash tests/mime_transfer_decode.sh
bash tests/inbound_mime_policy.sh
bash tests/feedback_mime_integration.sh
python3 -m json.tool schemas/mime-message.schema.json >/dev/null
python3 -m json.tool schemas/mime-inspection.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
