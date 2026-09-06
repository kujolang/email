#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_EMAIL_SUSTAINED_KUJO_BIN:-../kujo/target/release/kujo}" \
  bash tests/protocol_fuzz_soak.sh
python3 -m json.tool evidence/sustained-hardening/protocol-fuzz.json >/dev/null
git diff --check
