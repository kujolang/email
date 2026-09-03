#!/usr/bin/env python3
import hashlib
import hmac
import json
import pathlib
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


secret_path = pathlib.Path(sys.argv[1])
port_path = pathlib.Path(sys.argv[2])
observations_path = pathlib.Path(sys.argv[3])
summary_path = pathlib.Path(sys.argv[4])
crash_marker = pathlib.Path(sys.argv[5])
lock = threading.Lock()
active = 0
maximum_active = 0
crash_requests = 0


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_POST(self) -> None:
        global active, maximum_active, crash_requests
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(min(length, 1024 * 1024 + 1))
        delivery_id = self.headers.get("X-Kujo-Webhook-Delivery", "")
        timestamp = self.headers.get("X-Kujo-Webhook-Timestamp", "")
        signature = self.headers.get("X-Kujo-Webhook-Signature", "")
        secret = secret_path.read_text(encoding="utf-8").strip().encode()
        material = f"v1\n{timestamp}\n{delivery_id}\n{hashlib.sha256(body).hexdigest()}".encode()
        expected = "v1=" + hmac.new(secret, material, hashlib.sha256).hexdigest()
        valid = length == len(body) and hmac.compare_digest(signature, expected)
        try:
            payload = json.loads(body)
        except json.JSONDecodeError:
            payload = {}
            valid = False
        valid = valid and payload.get("delivery_id") == delivery_id
        valid = valid and str(payload.get("delivery_timestamp", "")) == timestamp
        valid = valid and self.headers.get("Idempotency-Key") == delivery_id
        valid = valid and payload.get("schema") == "dev.kujolang.email.event.webhook.v1"

        with lock:
            active += 1
            maximum_active = max(maximum_active, active)
            if self.path == "/crash":
                crash_requests += 1
                crash_number = crash_requests
            else:
                crash_number = 0
            with observations_path.open("a", encoding="utf-8") as stream:
                stream.write(json.dumps({
                    "path": self.path,
                    "delivery_id": delivery_id,
                    "signature_valid": valid,
                    "body_size": len(body),
                    "crash_number": crash_number,
                }, sort_keys=True) + "\n")
            summary_path.write_text(json.dumps({"active": active, "maximum_active": maximum_active}, sort_keys=True), encoding="utf-8")

        if self.path == "/crash" and crash_number == 1:
            crash_marker.write_text(delivery_id, encoding="utf-8")
            time.sleep(30)
        else:
            time.sleep(0.5)

        with lock:
            active -= 1
            summary_path.write_text(json.dumps({"active": active, "maximum_active": maximum_active}, sort_keys=True), encoding="utf-8")

        status = 204 if valid else 400
        try:
            self.send_response(status)
            self.send_header("Content-Length", "0")
            self.send_header("Connection", "close")
            self.end_headers()
        except (BrokenPipeError, ConnectionResetError):
            pass

    def log_message(self, _format: str, *_args: object) -> None:
        return


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
port_path.write_text(str(server.server_port), encoding="utf-8")
server.serve_forever()
