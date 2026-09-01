#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/verify-1788297810729-b522a9991d42416880d1d77e7e4931a3.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 58
assert eval_summary["total"] == 58
assert muzzle_summary["status"] == "success"
