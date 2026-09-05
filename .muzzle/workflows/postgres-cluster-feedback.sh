#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/cluster.kujo
"${KUJO_BIN}" check src/cluster_feedback.kujo
"${KUJO_BIN}" check src/cluster_blob_lifecycle.kujo
"${KUJO_BIN}" check src/cluster_reputation.kujo
"${KUJO_BIN}" check src/main.kujo
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_feedback.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_blob_lifecycle.sh
KUJO_BIN="${KUJO_BIN}" bash tests/feedback_api_integration.sh
KUJO_BIN="${KUJO_BIN}" bash tests/provider_feedback_integration.sh
python3 -m json.tool schemas/cluster-feedback-status.schema.json >/dev/null
python3 -m json.tool eval.postgres-cluster-feedback.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
