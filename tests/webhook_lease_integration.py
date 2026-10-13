"""Reclaim an expired lease at the real HTTP boundary before an old result returns."""
import http.server
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import threading


def main():
    repo = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="email-webhook-lease-") as temporary:
        root = Path(temporary)
        environment = dict(os.environ, KUJO_EMAIL_STATE_DIR=str(root / "state"),
                           KUJO_EMAIL_NOW="2026-08-31T00:00:00Z",
                           KUJO_EMAIL_ENABLE_LIVE_DELIVERY="0",
                           KUJO_EMAIL_ALLOW_INSECURE_WEBHOOK_FIXTURE="1")
        database = root / "state/email.db"
        observed = {}

        class Handler(http.server.BaseHTTPRequestHandler):
            response_status = 204

            def log_message(self, *args):
                pass

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                with sqlite3.connect(database) as db:
                    old = db.execute("SELECT lease_until FROM webhook_deliveries WHERE id=?", (body["delivery_id"],)).fetchone()[0]
                    # Deterministically schedule a legal competing claim at the
                    # response boundary, without waiting for real expiry or racing
                    # a second VM's startup against the HTTP deadline.
                    row = db.execute("UPDATE webhook_deliveries SET state='SENDING',lease_owner='same-worker',lease_until=? WHERE id=? AND state='SENDING' AND lease_until<=? RETURNING id", (old + 6, body["delivery_id"], old + 1)).fetchone()
                    assert row, "replacement must satisfy the expired-lease predicate"
                    observed["replacement"] = db.execute("SELECT * FROM webhook_deliveries WHERE id=?", (body["delivery_id"],)).fetchone()
                self.send_response(self.response_status)
                self.send_header("Content-Length", "0")
                self.end_headers()

        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()

        def cli(*args):
            result = subprocess.run([str(repo / "bin/kujo-email"), *args, "--compact"], env=environment, capture_output=True, text=True, timeout=120)
            assert result.returncode == 0, result.stderr[:500]
            return json.loads(result.stdout)

        try:
            assert cli("init", "example.com")["ok"]
            assert cli("webhook", "add", "--name", "lease-test", "--url", f"http://127.0.0.1:{server.server_port}/events", "--events", "email.accepted", "--secret-output-file", str(root / "webhook.secret"), "--apply")["ok"]
            for status in (204, 503):
                Handler.response_status = status
                observed.clear()
                accepted = cli("send", "--from", "billing@example.com", "--to", "customer@example.net", "--kind", "transactional", "--subject", "Fixture", "--text", "Fixture", "--idempotency-key", f"lease-probe-{status}")
                assert accepted["ok"]
                with sqlite3.connect(database) as db:
                    delivery = db.execute("SELECT d.id FROM webhook_deliveries d JOIN events e ON e.id=d.event_id WHERE e.message_id=?", (accepted["data"]["message_id"],)).fetchone()[0]
                result = cli("webhook", "deliver", "--id", delivery, "--worker", "same-worker", "--now-epoch", "1788134400", "--lease-seconds", "5")
                assert not result["ok"] and result["data"]["code"] == "EMAIL_WEBHOOK_LEASE_LOST", result
                assert "state" not in result["data"], "a lost lease must not claim a committed result"
                with sqlite3.connect(database) as db:
                    stored = db.execute("SELECT * FROM webhook_deliveries WHERE id=?", (delivery,)).fetchone()
                assert stored == observed["replacement"], "stale HTTP result changed the replacement lease or telemetry"
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)
    print("Webhook HTTP lease fencing: success and failure responses passed")


if __name__ == "__main__":
    main()
