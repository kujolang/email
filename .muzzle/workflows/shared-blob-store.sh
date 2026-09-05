#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN
"${KUJO_BIN}" check src/blob_store.kujo
"${KUJO_BIN}" check src/main.kujo
"${KUJO_BIN}" check tests/blob_store_unit.kujo
"${KUJO_BIN}" check tests/blob_store_put_worker.kujo
"${KUJO_BIN}" check tests/blob_store_mime_worker.kujo
unit_root="$(mktemp -d)"
chmod 700 "${unit_root}"
KUJO_EMAIL_BLOB_TEST_ROOT="${unit_root}" "${KUJO_BIN}" run tests/blob_store_unit.kujo --allow-fs --allow-env
bash tests/shared_blob_store.sh
bash tests/migrations.sh
python3 -m json.tool schemas/blob-store.schema.json >/dev/null
python3 -m json.tool schemas/migration-status.schema.json >/dev/null
git diff --check
