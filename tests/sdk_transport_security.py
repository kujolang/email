"""Independent loopback servers verify the Python SDK's redirect boundary."""
import importlib.util
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import threading

source = os.environ.get("EMAIL_SDK_PYTHON_SOURCE", str(Path(__file__).resolve().parents[1] / "sdk/python/kujo_email.py"))
spec = importlib.util.spec_from_file_location("kujo_email", source)
sdk = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sdk)
received = []
status = 302

class Sink(BaseHTTPRequestHandler):
    def do_GET(self):
        received.append(self.headers.get("Authorization"))
        body = b'{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{"result":{}}}'
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *args):
        pass

class Redirect(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(status)
        self.send_header("Location", f"http://127.0.0.1:{sink.server_port}/sink")
        self.send_header("Content-Length", "0")
        self.end_headers()
    def log_message(self, *args):
        pass

sink = ThreadingHTTPServer(("127.0.0.1", 0), Sink)
origin = ThreadingHTTPServer(("127.0.0.1", 0), Redirect)
threads = [threading.Thread(target=server.serve_forever, daemon=True) for server in (sink, origin)]
for thread in threads:
    thread.start()
try:
    for status in (301, 302, 303, 307, 308):
        client = sdk.Client(f"http://127.0.0.1:{origin.server_port}", "fixture-only-credential")
        try:
            client.trace("em_msg_fixture")
            raise AssertionError("SDK followed redirect")
        except sdk.KujoEmailError as failure:
            assert failure.code == "EMAIL_SDK_REDIRECT_DENIED", failure.code
        assert received == [], "redirect destination received a request"
    for url in ("http://localhost:80@outside.invalid", "https://user:password@example.test",
                "http://outside.invalid", "https://example.test/#fragment", "https://example.test/?query",
                "https://example.test/\n", "http://localhost:bad"):
        try:
            sdk.Client(url, "fixture-only-credential")
            raise AssertionError("invalid base URL accepted")
        except sdk.KujoEmailError as failure:
            assert failure.code == "EMAIL_SDK_CLIENT_INVALID", failure.code
    print(json.dumps({"python_redirect_cases": 5, "url_negatives": 7, "redirect_requests": len(received), "passed": True}))
finally:
    for server in (origin, sink):
        server.shutdown()
        server.server_close()
    for thread in threads:
        thread.join(timeout=2)
