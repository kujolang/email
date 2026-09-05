#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
"${KUJO_BIN}" check src/s3_store.kujo
"${KUJO_BIN}" check src/blob_store.kujo
"${KUJO_BIN}" check src/cluster_blob_lifecycle.kujo
"${KUJO_BIN}" check tests/s3_store_fixture.kujo
"${KUJO_BIN}" check tests/s3_inventory_fixture.kujo
KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 "${KUJO_BIN}" run evidence/capability-gaps/http-file-policy-options-gap.kujo \
  --untrusted --allow-net-client --allow-fs-read --allow-fs-write
KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 "${KUJO_BIN}" run evidence/capability-gaps/http-file-policy-options-gap.kujo \
  --interpreter --untrusted --allow-net-client --allow-fs-read --allow-fs-write
KUJO_BIN="${KUJO_BIN}" bash tests/s3_store_integration.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_s3_blob_lifecycle.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_blob_lifecycle.sh
python3 -m json.tool schemas/s3-store-config.schema.json >/dev/null
python3 -m json.tool schemas/s3-store-credentials.schema.json >/dev/null
python3 -m json.tool schemas/s3-store-fixture.schema.json >/dev/null
python3 -m json.tool schemas/s3-inventory-fixture.schema.json >/dev/null
python3 -m json.tool eval.s3-object-store.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
KUJO="${KUJO_BIN}" /Users/robertdevore/.local/bin/packwrite validate
git diff --check
