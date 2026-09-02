#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/eval-1788346429542-364a4bcabf0f490e9f8611735d88548a.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 78
assert eval_summary["total"] == 78
assert muzzle_summary["status"] == "success"
