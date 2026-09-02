#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/eval-1788364865982-e83384427a0b42e09e75fa4da45897cf.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 80
assert eval_summary["total"] == 80
assert muzzle_summary["status"] == "success"
