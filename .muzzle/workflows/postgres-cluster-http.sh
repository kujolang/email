#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/cluster.kujo
"${KUJO_BIN}" check src/abuse_limits.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check tests/cluster_http_setup.kujo
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_http.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_tls.sh
bash tests/api_integration.sh
python3 -m json.tool schemas/cluster-message-manifest.schema.json >/dev/null
python3 -m json.tool schemas/cluster.schema.json >/dev/null
python3 -m json.tool eval.postgres-cluster-http.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
