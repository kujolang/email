#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN

"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" run tests/inbound_smtp_test.kujo
"${KUJO_BIN}" run --interpreter tests/inbound_smtp_test.kujo
bash tests/smtp_implicit_tls_submission.sh
bash tests/smtp_submission_interop.sh
bash tests/smtp_concurrent_service.sh
bash tests/smtp_certificate_reload.sh
bash tests/smtp_service_drain.sh
bash tests/inbound_smtp_interop.sh
python3 -m json.tool schemas/smtp-service.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
git diff --check
