#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN
"${KUJO_BIN}" check src/auth_policy.kujo
"${KUJO_BIN}" check src/spf.kujo
"${KUJO_BIN}" check src/smtp_server.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" run tests/auth_policy_test.kujo
"${KUJO_BIN}" run tests/spf_evaluation_test.kujo
bash tests/spf_evaluation_integration.sh
bash tests/inbound_spf_preaccept.sh
python3 -m json.tool schemas/spf-evaluation.schema.json >/dev/null
git diff --check
