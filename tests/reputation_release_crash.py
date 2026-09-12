"""Kill the real release worker at a database-controlled pre-commit boundary."""
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import time

runtime, database, mode = sys.argv[1:]
root = Path(__file__).resolve().parents[1]
psql = ["psql", "-X", "-q", "-At", "--no-password", "-d", database]

def sql(statement):
    return subprocess.check_output([*psql, "-v", "ON_ERROR_STOP=1", "-c", statement], text=True, timeout=15).strip()

holder = subprocess.Popen(psql, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
worker = None
try:
    holder.stdin.write(b"SELECT pg_advisory_lock(876512);\n\\echo release-gate-held\n")
    holder.stdin.flush()
    output = b""
    deadline = time.monotonic() + 15
    while b"release-gate-held\n" not in output:
        assert time.monotonic() < deadline and len(output) < 4096, "release gate did not initialize"
        ready, _, _ = select.select([holder.stdout], [], [], 1)
        if ready:
            chunk = os.read(holder.stdout.fileno(), 4096)
            assert chunk, "release gate exited"
            output += chunk
    sql("CREATE FUNCTION release_crash_gate() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN PERFORM pg_advisory_xact_lock(876512); RETURN NEW; END $$; CREATE TRIGGER release_crash_gate BEFORE INSERT ON email_cluster_audit_records FOR EACH ROW EXECUTE FUNCTION release_crash_gate()")
    command = [runtime, "run", *(["--interpreter"] if mode == "interpreter" else []), str(root / "tests/reputation_release_postgres.kujo")]
    env = {**os.environ, "KUJO_EMAIL_RELEASE_TEST_MODE": "apply"}
    worker = subprocess.Popen(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    deadline = time.monotonic() + 60
    while sql("SELECT count(*) FROM pg_locks WHERE locktype='advisory' AND classid=0 AND objid=876512 AND NOT granted AND database=(SELECT oid FROM pg_database WHERE datname=current_database())") != "1":
        assert worker.poll() is None, "release exited before reaching the crash boundary"
        assert time.monotonic() < deadline, "release did not reach the crash boundary"
        time.sleep(0.05)
    worker.kill()
    worker.communicate(timeout=15)
    holder.terminate()
    holder.communicate(timeout=15)
    # The audit trigger runs after receipt, coverage, snapshot and warmup writes.
    sql("DROP TRIGGER release_crash_gate ON email_cluster_audit_records; DROP FUNCTION release_crash_gate()")
    assert sql("SELECT count(*) FROM email_cluster_reputation_releases") == "0"
    assert sql("SELECT count(*) FROM email_cluster_reputation_release_coverage") == "0"
    assert sql("SELECT state FROM email_cluster_reputation_snapshots") == "QUARANTINED"
    assert sql("SELECT ceiling_per_hour::text || ':' || healthy_windows::text FROM email_cluster_warmup_states") == "100:3"
    retried = subprocess.run(command, env=env, capture_output=True, text=True, timeout=90)
    assert retried.returncode == 0, retried.stderr
    receipt = json.loads(retried.stdout)
    assert receipt["ok"] and receipt["mutation_applied"] and not receipt["idempotent_replay"]
    assert sql("SELECT count(*) FROM email_cluster_reputation_releases") == "1"
finally:
    for process in (worker, holder):
        if process is not None and process.poll() is None:
            process.kill()
            process.communicate(timeout=15)
print(f"PostgreSQL release process-kill recovery: {mode} passed")
