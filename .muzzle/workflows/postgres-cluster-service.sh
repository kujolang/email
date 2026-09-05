#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/cluster_service.kujo
"${KUJO_BIN}" check src/cluster_service_runtime.kujo
"${KUJO_BIN}" check src/cluster.kujo
"${KUJO_BIN}" check src/scheduler.kujo
"${KUJO_BIN}" check src/smtp_server.kujo
"${KUJO_BIN}" check src/webhook_service.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check tests/cluster_service_projection.kujo
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_service.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_scheduler.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_scheduler_race.sh
python3 -m json.tool schemas/cluster-service-status.schema.json >/dev/null
python3 -m json.tool eval.postgres-cluster-service.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
