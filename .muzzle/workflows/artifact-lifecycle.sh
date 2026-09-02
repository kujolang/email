#!/usr/bin/env bash
set -euo pipefail

export KUJO_BIN=/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo
make check KUJO="${KUJO_BIN}"
bash tests/artifact_lifecycle.sh
bash tests/integration.sh
bash tests/api_integration.sh
bash tests/smtp_interop.sh
python3 -m json.tool schemas/artifact-collection.schema.json >/dev/null
python3 -m json.tool eval.json >/dev/null
git diff --check
