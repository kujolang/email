#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 - "${repo_dir}" <<'PY'
import json
import sys
from pathlib import Path

repo = Path(sys.argv[1])
runs = json.loads((repo / "evidence/sustained-hardening/muzzle-runs.json").read_text())
systemd = json.loads((repo / "evidence/systemd-live/muzzle-result.json").read_text())
assert runs["schema"] == "dev.kujolang.email.muzzle-run-index.v1"
assert runs["secrets_included"] is False
assert len(runs["runs"]) == 5
assert all(item["status"] == "success" and item["duration_ms"] > 0 for item in runs["runs"])
assert systemd["workflow"] == "systemd-live-certification"
assert systemd["exit_code"] == 0
assert systemd["status"] == "success"
assert systemd["timed_out"] is False
assert systemd["cancelled"] is False
assert systemd["secrets_included"] is False
PY

printf 'sustained Muzzle evidence contract passed\n'
