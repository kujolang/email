"""Real privileged CLI, secret-file boundary, schemas and repeatable approval."""
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import jsonschema
from concurrent.futures import ThreadPoolExecutor

ROOT = Path(__file__).resolve().parents[1]
(ROOT / ".muzzle/reports").mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=ROOT / ".muzzle/reports", prefix="release-cli-") as directory:
    fixture = Path(directory)
    env = {**os.environ, "KUJO_EMAIL_STATE_DIR": str(fixture / "state"),
           "KUJO_EMAIL_NOW_EPOCH": "1"}
    # This suite is explicitly SQLite even on a host running PostgreSQL tests.
    env.pop("KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE", None)
    def run(*args):
        result = subprocess.run([str(ROOT / "bin/kujo-email"), *args, "--compact"],
                                cwd=ROOT, env=env, capture_output=True, timeout=120)
        value = json.loads(result.stdout)
        assert b"0123456789abcdef" not in result.stdout + result.stderr
        if value["command"] == "reputation.release" and "schema" in value["data"]:
            jsonschema.validate(value["data"], json.loads((ROOT / "schemas/reputation-release.schema.json").read_text()))
        return value
    assert run("init", "example.com")["ok"]
    key = fixture / "release.key"
    assert run("credential", "create", "--name", "release", "--scopes", "email:reputation:release",
               "--secret-output-file", str(key), "--apply")["ok"]
    assert run("reputation", "evaluate", "--domain", "example.com", "--attempted", "10",
               "--accepted", "9", "--auth-failures", "1", "--apply")["ok"]
    common = ["reputation", "release", "--domain", "example.com", "--credential-file", str(key),
              "--audit-reason", "Reviewed authentication repairs", "--evidence-ref", "evidence:test:repair",
              "--idempotency-key", "cli-release-fixture"]
    first = run(*common)["data"]
    assert first["ok"] and first["expires_at"] > 1_700_000_000, "fixture epoch must not control release time"
    bound = [*common, "--expires-at", str(first["expires_at"])]
    assert run(*bound)["data"] == first, "identical state produces identical plan"
    wrong = run(*bound, "--plan-hash", "0" * 64, "--apply")
    assert not wrong["ok"] and wrong["data"]["code"] == "EMAIL_REPUTATION_RELEASE_PLAN_STALE"
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(lambda _: run(*bound, "--plan-hash", first["plan_hash"], "--apply"), range(2)))
    assert all(value["ok"] for value in results), results
    assert sum(value["data"]["mutation_applied"] for value in results) == 1
    assert sum(value["data"]["idempotent_replay"] for value in results) == 1
    applied = next(value for value in results if value["data"]["mutation_applied"])
    assert run(*bound, "--plan-hash", first["plan_hash"], "--apply")["data"]["idempotent_replay"]
    connection = sqlite3.connect(fixture / "state/email.db")
    assert connection.execute("SELECT reputation_state FROM domains").fetchone() == ("NEW",)
    assert connection.execute("SELECT count(*) FROM audit_records WHERE action='reputation.release'").fetchone() == (1,)
    secret = key.read_bytes().strip()
    assert secret not in json.dumps(applied).encode()
    fifo = fixture / "fifo"
    os.mkfifo(fifo, 0o600)
    link = fixture / "link"
    link.symlink_to(key)
    for path in (fifo, link):
        changed = list(common)
        changed[changed.index("--credential-file") + 1] = str(path)
        assert run(*changed)["data"]["code"] == "EMAIL_RELEASE_CREDENTIAL_FILE_UNSAFE"
    key.chmod(0o644)
    assert run(*common)["data"]["code"] == "EMAIL_RELEASE_CREDENTIAL_FILE_UNSAFE"
    warmup_before = connection.execute("SELECT * FROM warmup_states").fetchall()
    warmup_args = ["warmup", "evaluate", "--domain", "example.com", "--healthy-windows", "3", "--policy-ceiling", "1000"]
    warmup_plan = run(*warmup_args)
    assert warmup_plan["ok"] and warmup_plan["data"]["result"]["current_ceiling"] == 10
    assert connection.execute("SELECT * FROM warmup_states").fetchall() == warmup_before, "warmup plan must roll back without mutation"
    assert run(*warmup_args, "--apply")["ok"]
    assert connection.execute("SELECT ceiling_per_hour FROM warmup_states").fetchone() == (20,)
    connection.close()
print("Reputation release CLI: schema, deterministic plan, real clock, replay and private-file negatives passed")
