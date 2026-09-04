#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" run tests/imf_test.kujo
"${KUJO_BIN}" run --interpreter tests/imf_test.kujo
"${KUJO_BIN}" run tests/mime_test.kujo
"${KUJO_BIN}" run tests/smtp_test.kujo
python3 tests/imf_interop.py
python3 tests/imf_outbound_interop.py
python3 tests/mime_interop.py
bash tests/inbound_smtp_interop.sh
bash tests/inbound_mime_policy.sh
bash tests/mime_streaming_file.sh
bash tests/mime_transfer_decode.sh
bash tests/sdk_clients_test.sh
bash tests/migrations.sh
python3 -m json.tool schemas/imf.schema.json >/dev/null
python3 -m json.tool schemas/migration-status.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
git diff --check
