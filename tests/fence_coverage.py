"""Require real module coverage and a proven denied dependency."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
command = [os.environ["KUJO_BIN"], "run", str(repo.parent / "fence/fence.kujo"), "--", "check", "--format", "json"]
current = json.loads(subprocess.check_output(command, cwd=repo))
assert current["status"] == "passed"
assert sum(zone["files"] for zone in current["zones"]) == current["summary"]["files_scanned"]
assert current["summary"]["files_scanned"] >= 47
with tempfile.TemporaryDirectory(prefix="email-fence-") as temporary:
    fixture = Path(temporary)
    shutil.copyfile(repo / "fence.toml", fixture / "fence.toml")
    (fixture / "src").mkdir()
    (fixture / "src/core.kujo").write_text("from src.main import unsafe_dependency\n")
    (fixture / "src/main.kujo").write_text("export func unsafe_dependency() { return true }\n")
    denied = subprocess.run(command, cwd=fixture, capture_output=True, text=True)
    assert denied.returncode == 1, denied.stdout
    result = json.loads(denied.stdout)
    assert result["summary"]["errors"] >= 1
print(json.dumps({"passed": True, "mapped_files": current["summary"]["files_scanned"], "denied_dependency_proven": True}))
