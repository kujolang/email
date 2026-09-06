#!/usr/bin/env bash
set -euo pipefail

KUJO="${KUJO_EMAIL_SUSTAINED_KUJO_BIN:-../kujo/target/release/kujo}" \
KUJO_EMAIL_CLUSTER_SUSTAINED_COUNT=32 \
KUJO_EMAIL_CLUSTER_SUSTAINED_CONCURRENCY=1 \
KUJO_EMAIL_CLUSTER_REPORT_PATH="evidence/sustained-hardening/postgres-cluster.json" \
  bash tests/postgres_cluster_scheduler_race.sh
python3 -m json.tool evidence/sustained-hardening/postgres-cluster.json >/dev/null
git diff --check
