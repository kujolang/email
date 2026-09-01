#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/verify-1788302060134-3029f81a09b54df19aecdd9ad083982e.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 60
assert eval_summary["total"] == 60
assert muzzle_summary["status"] == "success"
