"""Real TLS regression: an incomplete POST must not own the mutation lease."""
import http.client
import json
import os
from pathlib import Path
import socket
import sqlite3
import ssl
import subprocess
import sys
import tempfile
import time


repo = Path(__file__).resolve().parents[1]
runtime = os.environ.get("KUJO_BIN", str(repo.parent / "kujo/target/release/kujo"))
with tempfile.TemporaryDirectory(prefix="email-admission-") as temporary:
    fixture = Path(temporary)
    env = dict(os.environ, KUJO_BIN=runtime, KUJO_EMAIL_STATE_DIR=str(fixture / "state"),
               KUJO_EMAIL_ENABLE_HTTPS_SERVICE="1")
    with open(fixture / "setup.log", "w") as log:
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
                        "-days", "1", "-subj", "/CN=localhost", "-addext",
                        "subjectAltName=DNS:localhost", "-keyout", str(fixture / "key.pem"),
                        "-out", str(fixture / "cert.pem")], check=True, stdout=log, stderr=log)
        (fixture / "key.pem").chmod(0o600)
        subprocess.run([str(repo / "bin/kujo-email"), "init", "example.com"],
                       env=env, check=True, stdout=log, stderr=log)
    with socket.socket() as reserve:
        reserve.bind(("127.0.0.1", 0))
        port = reserve.getsockname()[1]
    service_id = f"https:127.0.0.1:{port}"
    database = fixture / "state/email.db"
    def scalar(sql, parameters=()):
        with sqlite3.connect(database) as db:
            return db.execute(sql, parameters).fetchone()[0]
    with open(fixture / "server.log", "w") as log:
        server = subprocess.Popen([str(repo / "bin/kujo-email"), "server", "https-service",
            "--host", "127.0.0.1", "--port", str(port), "--max-connections", "2",
            "--max-concurrency", "2", "--max-connections-per-ip", "4", "--collect-results",
            "--max-session-seconds", "60", "--read-timeout-ms", "60000",
            "--certificate-path", str(fixture / "cert.pem"),
            "--private-key-path", str(fixture / "key.pem")], env=env, stdout=log, stderr=log)
        slow = None
        try:
            deadline = time.monotonic() + 30
            while scalar("SELECT COUNT(*) FROM https_service_controls WHERE service_id=? AND state='RUNNING'", (service_id,)) != 1:
                assert server.poll() is None, "service exited before startup"
                assert time.monotonic() < deadline, "service startup timed out"
                time.sleep(0.05)
            context = ssl.create_default_context(cafile=str(fixture / "cert.pem"))
            slow = context.wrap_socket(socket.create_connection(("127.0.0.1", port), timeout=15), server_hostname="localhost")
            slow.sendall(b"POST /v1/messages HTTP/1.1\r\nHost: localhost\r\nContent-Length: 100\r\n\r\n")
            deadline = time.monotonic() + 15
            while scalar("SELECT COUNT(*) FROM https_connection_events WHERE service_id=? AND reason_code='HTTPS_REQUEST_HEAD_READY'", (service_id,)) != 1:
                assert time.monotonic() < deadline, "incomplete request head was not processed"
                time.sleep(0.02)
            # The second request must finish while the first body is still absent.
            started = time.monotonic()
            client = http.client.HTTPSConnection("localhost", port, context=context, timeout=15)
            try:
                client.request("POST", "/v1/messages", body="{}", headers={"Content-Type": "application/json"})
                response = client.getresponse()
                payload = json.loads(response.read())
                assert response.status == 422, payload
                assert payload["data"]["result"]["code"] == "EMAIL_SUBMISSION_REQUIRED_FIELD", payload
            finally:
                client.close()
            assert scalar("SELECT COUNT(*) FROM https_mutation_leases WHERE service_id=?", (service_id,)) == 0
            assert scalar("SELECT COUNT(*) FROM messages") == 0
            print(json.dumps({"schema": "email.https-mutation-admission-test.v1", "passed": True,
                              "incomplete_body_holds_mutation_lease": False,
                              "other_post_latency_ms": round((time.monotonic() - started) * 1000, 3),
                              "unauthorized_messages": 0, "production_capacity_claim": False}))
        finally:
            failed = sys.exc_info()[0] is not None
            if slow is not None:
                slow.close()
            try:
                server.wait(timeout=10)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait(timeout=10)
            if failed:
                print((fixture / "server.log").read_text()[-6000:], file=sys.stderr)
