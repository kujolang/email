#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
export KUJO_BIN

bash tests/sdk_packaging.sh
bash tests/sdk_clients_test.sh
python3 -m json.tool schemas/sdk-packages.schema.json >/dev/null
python3 -m json.tool sdk/typescript/package.json >/dev/null
python3 -m json.tool sdk/typescript/tsconfig.json >/dev/null
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" /Users/robertdevore/2026/Kujolang/kujo-repos/spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
