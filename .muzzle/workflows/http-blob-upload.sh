#!/usr/bin/env bash
set -euo pipefail

export KUJO_BIN=/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo
"${KUJO_BIN}" check src/main.kujo --json
"${KUJO_BIN}" run --interpreter tests/message_test.kujo
python3 tests/message_submit_schema.py
"${KUJO_BIN}" run tests/message_test.kujo
bash tests/sdk_clients_test.sh
bash tests/http_blob_upload_recovery.sh
bash tests/api_integration.sh
bash tests/artifact_lifecycle.sh
python3 -m json.tool schemas/blob-upload.schema.json >/dev/null
python3 -m json.tool schemas/message-submit.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
git diff --check
