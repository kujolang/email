"""Upgrade real Email state and measure unchanged queries with retained history."""
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import statistics
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
BIN = str(ROOT / "bin/kujo-email")
QUERIES = {
    "queue_due": ("SELECT message_id FROM queue WHERE state IN ('QUEUED','DEFERRED') AND next_attempt_at<=? AND (lease_until IS NULL OR lease_until<=?) ORDER BY next_attempt_at,message_id LIMIT 1", (100, 100)),
    "tenant_events": ("SELECT rowid AS cursor,id,message_id,sequence,event_type,reason_code,evidence_ref,occurred_at FROM events WHERE tenant_id=? AND rowid>? ORDER BY rowid LIMIT ?", ("target", 0, 100)),
}


def measure(db):
    result = {}
    for name, (sql, arguments) in QUERIES.items():
        expected = db.execute(sql, arguments).fetchall()
        samples = []
        for _ in range(11):
            started = time.perf_counter_ns()
            assert db.execute(sql, arguments).fetchall() == expected
            samples.append((time.perf_counter_ns() - started) / 1e6)
        ticks = [0]
        def progress():
            ticks[0] += 1
            return 0
        db.set_progress_handler(progress, 100)
        assert db.execute(sql, arguments).fetchall() == expected
        db.set_progress_handler(None, 0)
        result[name] = {"median_ms": statistics.median(samples), "samples_ms": samples,
                        "plan": db.execute("EXPLAIN QUERY PLAN " + sql, arguments).fetchall(),
                        "rows": len(expected), "result_sha256": hashlib.sha256(json.dumps(expected).encode()).hexdigest(),
                        "vm_steps_rounded_down_100": ticks[0] * 100}
    return result


with tempfile.TemporaryDirectory(prefix="email-query-index-") as directory:
    env = {**os.environ, "KUJO_EMAIL_STATE_DIR": directory, "KUJO_EMAIL_NOW": "2026-09-07T00:00:00Z"}
    def run(*args, overrides=None):
        return subprocess.run([BIN, *args, "--compact"], env={**env, **(overrides or {})},
                              capture_output=True, timeout=120)
    initialized = run("init", "example.com")
    assert initialized.returncode == 0, initialized.stderr
    # The CLI changes this connection's schema externally. Avoid reusing an
    # EXPLAIN statement compiled before the migration when recording its plan.
    db = sqlite3.connect(Path(directory) / "email.db", cached_statements=0)
    # v40 only adds indexes: removing those and its history row reconstructs
    # the genuine v39 table format without changing earlier migration history.
    db.executescript("DROP INDEX queue_due_idx; DROP INDEX events_tenant_cursor_idx; DELETE FROM schema_migrations WHERE version>=40;")
    db.execute("INSERT INTO message_submissions(id,tenant_id,idempotency_key,request_hash,kind,sender,subject,recipient_count,attachment_count,created_at) VALUES ('cas','default','cas','hash','transactional','sender@example.com','fixture',1,0,'2026-09-07')")
    db.execute("INSERT INTO message_blobs(id,submission_id,kind,ordinal,path,size,sha256,storage_backend,storage_ref,content_type,created_at) VALUES ('cas-blob','cas','text',0,'/fixture/object',7,?,'shared-filesystem-cas',?,'text/plain','2026-09-07')", ("a" * 64, "blob:sha256:" + "a" * 64))
    original_blob = db.execute("SELECT * FROM message_blobs").fetchall()
    db.executemany("INSERT INTO messages(id,tenant_id,idempotency_key,kind,sender,recipient,subject,state,provider,created_at) VALUES (?,'default',?,'transactional','sender@example.com','recipient@example.net','fixture',?,'other','2026-09-07')",
                   ((f"q{i:07d}", f"key{i}", "DEFERRED" if i >= 99900 else "DELIVERED") for i in range(100000)))
    db.executemany("INSERT INTO queue(message_id,state,next_attempt_at) VALUES (?,?,?)",
                   ((f"q{i:07d}", "DEFERRED" if i >= 99900 else "DELIVERED", 100 if i >= 99900 else 0) for i in range(100000)))
    db.executemany("INSERT INTO events VALUES (?,?,?,?,?,?,?,?)",
                   ((f"e{i:07d}", f"q{i:07d}", "target" if i >= 99900 else "other", 1, "email.test", "FIXTURE", "evidence:fixture", "2026-09-07") for i in range(100000)))
    db.commit()
    before = measure(db)
    pages_before = db.execute("PRAGMA page_count").fetchone()[0]
    interrupted = run("queue", "status", overrides={"KUJO_EMAIL_ALLOW_MIGRATION_FIXTURE": "1", "KUJO_EMAIL_MIGRATION_FAIL_BEFORE_VERSION": "40"})
    assert interrupted.returncode == 4 and b"EMAIL_SCHEMA_MIGRATION_FIXTURE_INTERRUPTED" in interrupted.stdout + interrupted.stderr
    assert db.execute("SELECT MAX(version) FROM schema_migrations").fetchone()[0] == 39
    assert not db.execute("SELECT name FROM sqlite_master WHERE name IN ('queue_due_idx','events_tenant_cursor_idx')").fetchall()
    assert db.execute("SELECT * FROM message_blobs").fetchall() == original_blob
    started = time.perf_counter()
    processes = [subprocess.Popen([BIN, "queue", "status", "--compact"], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE) for _ in range(2)]
    for process in processes:
        stdout, stderr = process.communicate(timeout=120)
        assert process.returncode == 0 and json.loads(stdout)["ok"], stderr
    upgrade_ms = (time.perf_counter() - started) * 1000
    assert db.execute("SELECT MAX(version),COUNT(*) FROM schema_migrations").fetchone() == (41, 41)
    assert db.execute("SELECT * FROM message_blobs").fetchall() == original_blob
    assert db.execute("PRAGMA foreign_key_check").fetchall() == []
    after = measure(db)
    for name in before:
        assert before[name]["result_sha256"] == after[name]["result_sha256"]
        assert after[name]["vm_steps_rounded_down_100"] < 10000, "query work scales with unrelated history"
    assert any("queue_due_idx" in row[3] for row in after["queue_due"]["plan"])
    assert any("events_tenant_cursor_idx" in row[3] for row in after["tenant_events"]["plan"])
    # Exercise the real queue mutation, not only the read-only query oracle.
    leased = run("queue", "lease", "--worker", "index-fixture", "--now-epoch", "100", "--lease-seconds", "300")
    value = json.loads(leased.stdout)
    assert leased.returncode == 0 and value["ok"] and value["data"]["leased"], value
    assert value["data"]["lease"]["message_id"] == "q0099900", value
    page_size = db.execute("PRAGMA page_size").fetchone()[0]
    pages_after = db.execute("PRAGMA page_count").fetchone()[0]
    receipt = {"schema": "email.query-index-migration-test.v1", "passed": True, "rows_per_table": 100000,
               "before": before, "after": after, "concurrent_upgrade_ms": upgrade_ms,
               "database_growth_bytes": (pages_after - pages_before) * page_size, "sqlite_version": sqlite3.sqlite_version,
               "cas_metadata_preserved": True, "rollback_verified": True,
               "scope": "warm-cache SQLite queries, deterministic fixture; not end-to-end capacity; growth includes migration and one lease event"}
    output = os.environ.get("EMAIL_QUERY_INDEX_REPORT")
    if output:
        Path(output).write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps({"passed": True, "rows_per_table": 100000, "cas_metadata_preserved": True,
                      "before_median_ms": {k: v["median_ms"] for k, v in before.items()},
                      "after_median_ms": {k: v["median_ms"] for k, v in after.items()}, "report": output}))
    db.close()
