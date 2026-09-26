"""Execute release contracts using production migration and snapshot declarations."""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
KUJO = os.environ.get("KUJO_BIN", str(ROOT.parent / "kujo/target/release/kujo"))
source = (ROOT / "src/main.kujo").read_text()
entry = "\nlet argv := args()\n"
assert source.count(entry) == 1
probe = source.split(entry)[0] + (ROOT / "tests/reputation_release_cases.kujo").read_text()
(ROOT / ".muzzle/reports").mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=ROOT / ".muzzle/reports", prefix="release-") as directory:
    fixture = Path(directory)
    harness = fixture / "release.kujo"
    harness.write_text(probe)
    outputs = []
    for mode in ([], ["--interpreter"]):
        env = {**os.environ, "KUJO_EMAIL_STATE_DIR": str(fixture / ("interpreter" if mode else "vm"))}
        result = subprocess.run([KUJO, "run", *mode, str(harness)], cwd=ROOT,
                                env=env, capture_output=True, timeout=180)
        assert result.returncode == 0, result.stdout + result.stderr
        outputs.append(result.stdout)
    assert outputs[0] == outputs[1], "release contracts differ between engines"
print("Reputation release SQLite: both engines passed")
