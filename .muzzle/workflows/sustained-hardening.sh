#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_EMAIL_SUSTAINED_KUJO_BIN:-../kujo/target/release/kujo}" \
  bash tests/sustained_hardening.sh
python3 -m json.tool evidence/sustained-hardening/receipt.json >/dev/null
python3 -m json.tool schemas/sustained-hardening.schema.json >/dev/null
python3 -m json.tool schemas/postgres-cluster-sustained.schema.json >/dev/null
git diff --check
