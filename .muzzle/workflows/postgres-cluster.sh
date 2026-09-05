#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/cluster.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check tests/cluster_init_fixture.kujo
"${KUJO_BIN}" check tests/cluster_setup_test.kujo
"${KUJO_BIN}" check tests/cluster_lease_worker.kujo
"${KUJO_BIN}" check tests/cluster_finalize_test.kujo
"${KUJO_BIN}" check tests/postgres_cluster_tls_probe.kujo
KUJO="${KUJO_BIN}" bash tests/postgres_cluster.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_tls.sh
python3 -m json.tool schemas/cluster.schema.json >/dev/null
python3 -m json.tool eval.postgres-cluster.json >/dev/null
python3 -m json.tool eval.postgres-tls.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
