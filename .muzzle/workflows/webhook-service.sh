#!/usr/bin/env bash
set -euo pipefail

export KUJO_BIN=/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo
"${KUJO_BIN}" check src/webhook_service.kujo --json
"${KUJO_BIN}" check src/main.kujo --json
"${KUJO_BIN}" run tests/webhook_service_test.kujo
bash tests/webhook_service.sh
bash tests/webhook_integration.sh
bash tests/systemd_supervision.sh
python3 -m json.tool schemas/webhook-service.schema.json >/dev/null
python3 -m json.tool schemas/webhook-service-control.schema.json >/dev/null
python3 -m json.tool deploy/systemd/manifest.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
git diff --check
