#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/verify-1788292279604-8b3dd8f512454a8d84637154ea930d74.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 56
assert eval_summary["total"] == 56
assert muzzle_summary["status"] == "success"
