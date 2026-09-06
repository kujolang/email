"""Independent regression for coalesced clamd command and data frames."""
import json
from pathlib import Path
import socket
import struct
import subprocess
import sys
import tempfile
import time

repo = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as directory:
    with socket.socket() as reserve:
        reserve.bind(("127.0.0.1", 0))
        port = reserve.getsockname()[1]
    evidence = Path(directory) / "receipt.jsonl"
    process = subprocess.Popen([sys.executable, str(repo / "tests/fixtures/clamd_fixture.py"),
                                "--port", str(port), "--connections", "1", "--evidence", str(evidence)])
    try:
        deadline = time.monotonic() + 5
        while True:
            try:
                client = socket.create_connection(("127.0.0.1", port), timeout=2)
                break
            except OSError:
                assert process.poll() is None and time.monotonic() < deadline
                time.sleep(0.02)
        with client:
            client.sendall(b"zINSTREAM\0" + struct.pack("!I", 4) + b"test" + struct.pack("!I", 0))
            response = bytearray()
            while not response.endswith(b"\0"):
                chunk = client.recv(128)
                assert chunk, "fixture closed before response"
                response.extend(chunk)
            assert response == b"stream: OK\0"
        assert process.wait(timeout=5) == 0
        assert json.loads(evidence.read_text())["bytes"] == 4
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
print("clamd coalesced-frame regression: passed")
