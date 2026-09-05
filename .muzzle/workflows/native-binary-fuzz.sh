#!/usr/bin/env bash
set -euo pipefail

FUZZ_SECONDS="${FUZZ_SECONDS:-15}" bash tests/native_binary_fuzz.sh
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN:-../kujo/target/debug/kujo}" \
  ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
