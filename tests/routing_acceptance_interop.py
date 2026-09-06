"""Independent loopback SMTP oracle for transport-to-queue acceptance stages."""
import concurrent.futures
import json
import os
from pathlib import Path
import socket
import subprocess

ROOT = Path(__file__).resolve().parents[1]
KUJO = os.environ.get("KUJO_BIN", str(ROOT.parent / "kujo/target/release/kujo"))


def serve(listener, early, final):
    with listener:
        connection, _ = listener.accept()
        with connection:
            connection.settimeout(30)
            stream = connection.makefile("rb")
            connection.sendall(b"220 fixture\r\n")
            assert stream.readline(1024).startswith(b"EHLO ")
            connection.sendall(b"250 fixture\r\n")
            assert stream.readline(1024).startswith(b"MAIL FROM:")
            connection.sendall(b"220 unexpected\r\n" if early else b"250 sender\r\n")
            data_received = False
            if not early:
                assert stream.readline(1024).startswith(b"RCPT TO:")
                connection.sendall(b"250 recipient\r\n")
                assert stream.readline(1024) == b"DATA\r\n"
                connection.sendall(b"354 send data\r\n")
                for _ in range(16):
                    line = stream.readline(1024)
                    assert line
                    if line == b".\r\n":
                        data_received = True
                        break
                assert data_received
                connection.sendall(str(final).encode() + b" fixture\r\n")
            assert stream.readline(1024) == b"QUIT\r\n"
            connection.sendall(b"221 bye\r\n")
            return data_received


for interpreter in (False, True):
    for early, final, state, action in (
        (True, 220, "DEFERRED", "next_direct"),
        (False, 354, "QUARANTINED", "quarantine"),
        (False, 250, "DELIVERED", "complete"),
        (False, 550, "BOUNCED", "terminate"),
    ):
        listener = socket.socket()
        listener.settimeout(30)
        listener.bind(("127.0.0.1", 0))
        listener.listen(1)
        port = listener.getsockname()[1]
        with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
            future = pool.submit(serve, listener, early, final)
            command = [KUJO, "run", "tests/routing_acceptance_fixture.kujo"]
            if interpreter:
                command.append("--interpreter")
            run = subprocess.run(command, cwd=ROOT, env={**os.environ, "KUJO_EMAIL_ROUTING_FIXTURE_PORT": str(port)}, capture_output=True, text=True, timeout=40)
            assert run.returncode == 0, run.stderr
            result = json.loads(run.stdout)
            assert future.result(timeout=5) == (not early)
        assert result["decision"]["state"] == state, result
        assert result["fallback"]["action"] == action, result
        assert result["transport"]["ok"] == (state == "DELIVERED"), result
        assert result["decision"]["duplicate_risk"] == (state == "QUARANTINED"), result
print("routing acceptance interoperability: 8 independent SMTP sessions passed")
