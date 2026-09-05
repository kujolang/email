#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/cluster.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check src/smtp_server.kujo
"${KUJO_BIN}" check tests/cluster_delivery_result_test.kujo
KUJO="${KUJO_BIN}" bash tests/postgres_cluster.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_scheduler.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_scheduler_race.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_projection_conflict.sh
KUJO_BIN="${KUJO_BIN}" bash tests/scheduler_service.sh
KUJO_BIN="${KUJO_BIN}" bash tests/smtp_interop.sh
KUJO_BIN="${KUJO_BIN}" bash tests/delivery_crash_recovery.sh
python3 -m json.tool schemas/cluster-message-manifest.schema.json >/dev/null
python3 -m json.tool eval.postgres-cluster-scheduler.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
