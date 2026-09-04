#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN
"${KUJO_BIN}" check src/dns_provider.kujo
"${KUJO_BIN}" check tests/dns_provider_test.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" run tests/dns_provider_test.kujo
bash tests/dns_provider_integration.sh
bash tests/migrations.sh
python3 -m json.tool schemas/dns-plan.schema.json >/dev/null
python3 -m json.tool schemas/dns-apply.schema.json >/dev/null
git diff --check
