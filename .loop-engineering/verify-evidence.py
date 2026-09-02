#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/verify-1788306601595-485ba04963184aa68b449977015e2736.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 63
assert eval_summary["total"] == 63
assert muzzle_summary["status"] == "success"
