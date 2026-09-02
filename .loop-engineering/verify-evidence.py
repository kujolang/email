#!/usr/bin/env python3
import json
from pathlib import Path


eval_summary = json.loads(Path(".eval-results/summary.json").read_text())
muzzle_summary = json.loads(
    Path(
        ".muzzle/reports/eval-1788339840900-bc6de44e84c44a4185332be195bb0e0c.json"
    ).read_text()
)

assert eval_summary["status"] == "PASS"
assert eval_summary["passed"] == 76
assert eval_summary["total"] == 76
assert muzzle_summary["status"] == "success"
