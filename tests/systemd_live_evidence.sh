#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 - "${repo_dir}" <<'PY'
import json
import sys
from pathlib import Path

import jsonschema

repo = Path(sys.argv[1])
receipt = json.loads((repo / "evidence/systemd-live/receipt.json").read_text())
schema = json.loads((repo / "schemas/systemd-live-certification.schema.json").read_text())
jsonschema.validate(receipt, schema)
assert receipt["services"] == 5
assert receipt["soak_seconds"] >= 130
assert receipt["forced_restart_passed"] is True
assert receipt["vm_reboot_recovery_passed"] is True
assert receipt["public_network_claim"] is False
assert receipt["secrets_included"] is False
assert receipt["message_content_included"] is False
PY

printf 'live systemd evidence contract passed\n'
