"""Use stdlib HTTP framing while capturing writes instead of opening a socket."""
import http.client
import io
import json
from pathlib import Path
import sys
import tempfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "sdk/python"))
from kujo_email import Client, KujoEmailError

connections = []
on_headers = None


class WireConnection(http.client.HTTPConnection):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.writes = []
        self.closed = False
        self.responded = False
        connections.append(self)

    def send(self, data):
        # HTTPConnection.request and _send_output remain the real stdlib code.
        if not self.writes and on_headers:
            on_headers()
        self.writes.append(bytes(data))

    def getresponse(self):
        self.responded = True
        class Response:
            status = 200
            def read(self, limit):
                return b'{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{}}'
        return Response()

    def close(self):
        self.closed = True


with patch("kujo_email.http.client.HTTPConnection", WireConnection):
    for payload, size in [(b"fixtureEXCESS", 7), (b"a" * 200000, 150000)]:
        Client._http_file_transport("http://127.0.0.1/v1/blobs", "PUT", {}, io.BytesIO(payload), size)
        connection = connections[-1]
        head, body = b"".join(connection.writes).split(b"\r\n\r\n", 1)
        assert f"Content-Length: {size}".encode() in head
        assert b"Transfer-Encoding:" not in head
        assert body == payload[:size]
        assert all(len(chunk) <= 65536 for chunk in connection.writes[1:])
        assert connection.closed

    with tempfile.TemporaryDirectory() as directory:
        source = Path(directory) / "source"
        source.write_bytes(b"fixture")
        on_headers = lambda: source.write_bytes(b"fixtureEXCESS")
        Client("http://127.0.0.1", "fixture").upload_blob(str(source), "fixture", "text/plain", "grow")
        assert b"".join(connections[-1].writes).split(b"\r\n\r\n", 1)[1] == b"fixture"
        source.write_bytes(b"fixture")
        on_headers = lambda: source.write_bytes(b"")
        try:
            Client("http://127.0.0.1", "fixture").upload_blob(str(source), "fixture", "text/plain", "shrink")
        except KujoEmailError as error:
            assert error.code == "EMAIL_SDK_BLOB_SIZE_INVALID"
        else:
            raise AssertionError("short file accepted")
        assert connections[-1].closed and not connections[-1].responded

print(json.dumps({"passed": True, "declared_bytes": 7, "sent_bytes": 7,
                  "growing_file_bounded": True, "short_file_rejected": True, "max_chunk_bytes": 65536}))
