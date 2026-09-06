#!/usr/bin/env bash
set -euo pipefail
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT
python3 tests/sdk_transport_security.py
python3 tests/sdk_python_test.py
tsc --strict --target ES2020 --module commonjs --lib ES2020,DOM --rootDir . --outDir "${fixture_dir}" sdk/typescript/index.ts tests/sdk_typescript_test.ts
node "${fixture_dir}/tests/sdk_typescript_test.js"
node tests/sdk_transport_security.cjs "${fixture_dir}/sdk/typescript/index.js"
