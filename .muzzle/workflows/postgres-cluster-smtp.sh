#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/smtp_server.kujo
"${KUJO_BIN}" check src/cluster.kujo
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_smtp_submission.sh
KUJO_BIN="${KUJO_BIN}" bash tests/smtp_submission_interop.sh
KUJO_BIN="${KUJO_BIN}" bash tests/smtp_concurrent_service.sh
python3 -m json.tool eval.postgres-cluster-smtp.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
