#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN

"${KUJO_BIN}" check mcp/server.kujo
bash tests/mcp_server_integration.sh
python3 -m json.tool mcp/mcp.manifest.json >/dev/null
python3 -m json.tool schemas/mcp-tool-result.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
