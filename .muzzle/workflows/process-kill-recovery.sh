#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
KUJO_BIN="${KUJO_BIN}" bash tests/inbound_process_kill.sh
KUJO_BIN="${KUJO_BIN}" bash tests/delivery_crash_recovery.sh
KUJO_BIN="${KUJO_BIN}" bash tests/delivery_ambiguity_campaign.sh
python3 - <<'PY'
import ast
from pathlib import Path
ast.parse(Path("tests/smtp_fixture.py").read_text(encoding="utf-8"))
PY
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
git diff --check
