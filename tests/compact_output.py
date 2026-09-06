"""The opt-in compact projection preserves every field and deterministic byte order."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="email-compact-") as state:
    env = dict(os.environ, KUJO_EMAIL_STATE_DIR=state, KUJO_EMAIL_NOW="2026-09-06T00:00:00Z")
    def run(*args):
        return subprocess.check_output([str(repo / "bin/kujo-email"), *args], env=env)
    run("init", "example.com")
    measurements = []
    budgets = {"queue": 512, "dns": 4096}
    for arguments in [("queue", "status"), ("dns", "plan", "--domain", "example.com")]:
        pretty = run(*arguments)
        compact = run(*arguments, "--compact")
        assert json.loads(pretty) == json.loads(compact)
        assert json.loads(compact)["ok"] is True
        assert compact == run(*arguments, "--compact")
        assert compact.count(b"\n") == 1
        assert len(compact) < len(pretty) * 0.85, "compact envelope regressed"
        assert len(compact) <= budgets[arguments[0]], "agent context byte budget exceeded"
        measurements.append({"command": arguments[0], "pretty_bytes": len(pretty), "compact_bytes": len(compact)})
    print(json.dumps({"schema": "email.compact-output-test.v1", "passed": True,
                      "exact_json_parity": True, "repeatable": True, "measurements": measurements}))
