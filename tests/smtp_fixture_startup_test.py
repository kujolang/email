#!/usr/bin/env python3
"""Exercise setup and SMTP deadlines independently with real loopback TLS."""

import json
import smtplib
import ssl
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from threading import Event
from unittest.mock import patch
from pathlib import Path
from smtp_fixture_setup import publish_port


def atomic_port_publication_case(root):
    port = root / "atomic.port"
    writing, release = Event(), Event()
    original_write = Path.write_text

    def interrupted_write(path, text, **kwargs):
        original_write(path, "", **kwargs)
        writing.set()
        assert release.wait(5), "publication test did not release writer"
        return original_write(path, text, **kwargs)

    with patch.object(Path, "write_text", interrupted_write), ThreadPoolExecutor(max_workers=1) as pool:
        pending = pool.submit(publish_port, port, 2525)
        try:
            assert writing.wait(5), "writer did not reach the empty-file boundary"
            assert not port.exists(), "readiness path exposed an incomplete port"
        finally:
            release.set()
        pending.result(timeout=5)
    assert port.read_text() == "2525"
    assert list(root.glob("atomic.port.*")) == [], "staging file leaked"


def single_startup_cases(fixture, root, cert, key):
    for case in ("delayed-ready", "never-ready", "ready-without-client"):
        port, ready, transcript = [root / f"single-{case}.{suffix}" for suffix in ("port", "ready", "json")]
        process = subprocess.Popen([
            sys.executable, str(fixture), "--port-file", str(port),
            "--cert", str(cert), "--key", str(key), "--transcript", str(transcript),
            "--omit-starttls", "--ready-file", str(ready),
            "--accept-timeout-seconds", "1", "--setup-timeout-seconds",
            "1" if case == "never-ready" else "5",
        ], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            deadline = time.monotonic() + 5
            while not port.is_file():
                assert process.poll() is None
                assert time.monotonic() < deadline
                time.sleep(0.02)
            if case == "delayed-ready":
                time.sleep(1.5)  # Deliberately exceed the network deadline during setup.
                assert process.poll() is None, "accept deadline included configuration"
                ready.touch()
                client = smtplib.SMTP("localhost", int(port.read_text()), timeout=5)
                try:
                    assert client.ehlo()[0] == 250
                finally:
                    client.close()
                _, errors = process.communicate(timeout=5)
                assert process.returncode == 0, errors.decode()
                assert json.loads(transcript.read_text())["commands"] == ["EHLO"]
            else:
                if case == "ready-without-client":
                    ready.touch()
                _, errors = process.communicate(timeout=3)
                assert process.returncode != 0
                expected = b"fixture setup did not become ready" if case == "never-ready" else b"timed out"
                assert expected in errors, errors.decode()
                assert not transcript.exists()
        finally:
            if process.poll() is None:
                process.kill()
            process.communicate(timeout=5)


def main():
    fixture = Path(__file__).with_name("smtp_multi_fixture.py")
    with tempfile.TemporaryDirectory(prefix="email-smtp-startup-") as temporary:
        root = Path(temporary)
        atomic_port_publication_case(root)
        cert, key = root / "cert.pem", root / "key.pem"
        subprocess.run([
            "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
            "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
            "-keyout", str(key), "-out", str(cert),
        ], check=True, capture_output=True, timeout=30)
        for case in ("delayed-ready", "never-ready"):
            port, ready, transcript = [root / f"{case}.{suffix}" for suffix in ("port", "ready", "json")]
            command = [
                sys.executable, str(fixture), "--port-file", str(port),
                "--cert", str(cert), "--key", str(key), "--transcript", str(transcript),
                "--sessions", "1", "--accept-timeout-seconds", "1",
                "--ready-file", str(ready), "--setup-timeout-seconds", "5" if case == "delayed-ready" else "1",
                "--auth-username", "fixture", "--auth-password", "fixture",
            ]
            process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            try:
                deadline = time.monotonic() + 5
                while not port.is_file():
                    assert process.poll() is None, "fixture exited before binding"
                    assert time.monotonic() < deadline, "fixture did not bind"
                    time.sleep(0.02)
                if case == "delayed-ready":
                    time.sleep(1.5)  # Longer than the one-second accept deadline.
                    assert process.poll() is None, "accept deadline included setup time"
                    ready.touch()
                    with smtplib.SMTP("localhost", int(port.read_text()), timeout=5) as client:
                        client.ehlo()
                        client.starttls(context=ssl.create_default_context(cafile=str(cert)))
                        client.ehlo()
                        client.login("fixture", "fixture", initial_response_ok=False)
                        assert client.sendmail("sender@example.com", ["recipient@example.net"],
                                               "Subject: fixture\r\n\r\nbody\r\n",
                                               mail_options=("BODY=8BITMIME",)) == {}
                    _, errors = process.communicate(timeout=5)
                    assert process.returncode == 0, errors.decode()
                    sessions = json.loads(transcript.read_text())["sessions"]
                    assert len(sessions) == 1 and sessions[0]["authenticated"]
                else:
                    _, errors = process.communicate(timeout=3)
                    assert process.returncode != 0
                    assert b"fixture setup did not become ready" in errors
                    assert not transcript.exists()
            finally:
                if process.poll() is None:
                    process.kill()
                process.communicate(timeout=5)
        # Crash tests must distinguish VM startup from connected SMTP work.
        single = fixture.with_name("smtp_fixture.py")
        single_startup_cases(single, root, cert, key)
        port, connected, transcript = [root / f"connected.{suffix}" for suffix in ("port", "marker", "json")]
        process = subprocess.Popen([
            sys.executable, str(single), "--port-file", str(port),
            "--cert", str(cert), "--key", str(key), "--transcript", str(transcript),
            "--omit-starttls", "--connection-established", str(connected),
        ], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            deadline = time.monotonic() + 5
            while not port.is_file():
                assert process.poll() is None
                assert time.monotonic() < deadline
                time.sleep(0.02)
            assert not connected.exists(), "connection marker published before a peer connected"
            client = smtplib.SMTP("localhost", int(port.read_text()), timeout=5)
            try:
                assert connected.read_text() == "CONNECTED\n"
                assert client.ehlo()[0] == 250
            finally:
                client.close()
            _, errors = process.communicate(timeout=5)
            assert process.returncode == 0, errors.decode()
            assert json.loads(transcript.read_text())["commands"] == ["EHLO"]
        finally:
            if process.poll() is None:
                process.kill()
            process.communicate(timeout=5)
    print("SMTP fixture startup boundaries: 7 passed")


if __name__ == "__main__":
    main()
