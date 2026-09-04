#!/usr/bin/env python3
import hashlib
import hmac
import json
import pathlib
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


secret_path = pathlib.Path(sys.argv[1])
port_path = pathlib.Path(sys.argv[2])
observations_path = pathlib.Path(sys.argv[3])
previous_secret_path = pathlib.Path(sys.argv[4]) if len(sys.argv) > 4 else None
attempts: dict[str, int] = {}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_POST(self) -> None:
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(min(length, 1024 * 1024 + 1))
        delivery_id = self.headers.get("X-Kujo-Webhook-Delivery", "")
        timestamp = self.headers.get("X-Kujo-Webhook-Timestamp", "")
        signature = self.headers.get("X-Kujo-Webhook-Signature", "")
        secret = secret_path.read_text(encoding="utf-8").strip().encode()
        material = f"v1\n{timestamp}\n{delivery_id}\n{hashlib.sha256(body).hexdigest()}".encode()
        expected = "v1=" + hmac.new(secret, material, hashlib.sha256).hexdigest()
        valid = length == len(body) and hmac.compare_digest(signature, expected)
        previous_signature = self.headers.get("X-Kujo-Webhook-Signature-Previous", "")
        previous_valid = previous_signature == ""
        if previous_secret_path is not None:
            previous_secret = previous_secret_path.read_text(encoding="utf-8").strip().encode()
            previous_expected = "v1=" + hmac.new(previous_secret, material, hashlib.sha256).hexdigest()
            previous_valid = hmac.compare_digest(previous_signature, previous_expected)
        payload: dict[str, object] = {}
        try:
            payload = json.loads(body)
        except json.JSONDecodeError:
            valid = False
        valid = valid and payload.get("delivery_id") == delivery_id
        valid = valid and str(payload.get("delivery_timestamp", "")) == timestamp
        valid = valid and self.headers.get("Idempotency-Key") == delivery_id
        valid = valid and self.headers.get("Content-Type") == "application/json"
        valid = valid and payload.get("schema") == "dev.kujolang.email.event.webhook.v1"
        event = payload.get("event", {})
        valid = valid and isinstance(event, dict) and "evidence_ref" in event
        observation = {
            "path": self.path,
            "delivery_id": delivery_id,
            "event_id": self.headers.get("X-Kujo-Webhook-Event"),
            "timestamp": timestamp,
            "signature_valid": valid,
            "previous_signature_valid": previous_valid,
            "key_id": self.headers.get("X-Kujo-Webhook-Key-Id", ""),
            "previous_key_id": self.headers.get("X-Kujo-Webhook-Previous-Key-Id", ""),
            "body_sha256": hashlib.sha256(body).hexdigest(),
            "body_size": len(body),
        }
        with observations_path.open("a", encoding="utf-8") as stream:
            stream.write(json.dumps(observation, sort_keys=True) + "\n")

        attempts[self.path] = attempts.get(self.path, 0) + 1
        if not valid:
            status = 400
        elif self.path == "/retry" and attempts[self.path] == 1:
            status = 503
        elif self.path == "/redirect":
            status = 302
        else:
            status = 204
        self.send_response(status)
        if status == 302:
            self.send_header("Location", "http://127.0.0.1:1/private")
        self.send_header("Content-Length", "0")
        self.send_header("Connection", "close")
        self.end_headers()

    def log_message(self, _format: str, *_args: object) -> None:
        return


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
port_path.write_text(str(server.server_port), encoding="utf-8")
server.serve_forever()
