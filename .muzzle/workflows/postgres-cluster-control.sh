#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/cluster.kujo
"${KUJO_BIN}" check src/control_snapshot.kujo
"${KUJO_BIN}" check src/cluster_control_runtime.kujo
"${KUJO_BIN}" check src/smtp_server.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check tests/cluster_control_runtime_test.kujo
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_control.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_http.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_smtp_submission.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_scheduler.sh
python3 -m json.tool schemas/cluster-control-snapshot.schema.json >/dev/null
python3 -m json.tool schemas/cluster.schema.json >/dev/null
python3 -m json.tool eval.postgres-cluster.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
