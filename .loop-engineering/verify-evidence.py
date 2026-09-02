#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/eval-1788321797483-b1d10d3216b6462280b00f4874af619b.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 64
assert eval_summary["total"] == 64
assert muzzle_summary["status"] == "success"
