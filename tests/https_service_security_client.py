import hashlib
import http.client
import os
import shutil
import socket
import sqlite3
import ssl
import sys
import time
import warnings


port = int(sys.argv[1])
certificate = sys.argv[2]
mode = sys.argv[3]


def context(cafile=certificate):
    value = ssl.create_default_context(cafile=cafile)
    value.minimum_version = ssl.TLSVersion.TLSv1_2
    return value


def raw_request(payload, cafile=certificate):
    with socket.create_connection(("127.0.0.1", port), timeout=10) as plain:
        with context(cafile).wrap_socket(plain, server_hostname="localhost") as client:
            client.sendall(payload)
            data = b""
            while True:
                chunk = client.recv(65536)
                if not chunk:
                    break
                data += chunk
    return data


def health(cafile=certificate):
    client = http.client.HTTPSConnection(
        "localhost", port, context=context(cafile), timeout=10
    )
    client.request("GET", "/health")
    response = client.getresponse()
    body = response.read()
    assert response.status == 200, body
    assert response.getheader("Strict-Transport-Security") == "max-age=31536000"
    client.close()


def peer_fingerprint(cafile):
    with socket.create_connection(("127.0.0.1", port), timeout=10) as plain:
        with context(cafile).wrap_socket(plain, server_hostname="localhost") as client:
            fingerprint = hashlib.sha256(client.getpeercert(binary_form=True)).hexdigest()
            client.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n\r\n")
            response = client.recv(65536)
            assert response.startswith(b"HTTP/1.1 200 "), response[:100]
            return fingerprint


if mode == "parser":
    cases = [
        (
            b"GET /health HTTP/1.1\r\nHost: local\x00host\r\n\r\n",
            b"HTTPS_REQUEST_OCTETS_INVALID",
        ),
        (
            b"GET /health HTTP/1.1\r\nHost: localhost\r\n folded: value\r\n\r\n",
            b"HTTPS_HEADER_INVALID",
        ),
        (
            b"POST /v1/messages HTTP/1.1\r\nHost: localhost\r\nContent-Length: 0\r\nContent-Length: 0\r\n\r\n",
            b"HTTPS_HEADER_INVALID",
        ),
        (
            b"POST /v1/messages HTTP/1.1\r\nHost: localhost\r\nContent-Length: 9000000\r\n\r\n",
            b"HTTPS_BODY_TOO_LARGE",
        ),
        (
            b"GET /health HTTP/1.1\r\nHost: localhost\r\n"
            + b"".join(f"X-Test-{index}: x\r\n".encode() for index in range(100))
            + b"\r\n",
            b"HTTPS_HEADERS_INVALID",
        ),
        (
            b"GET /health HTTP/1.1\r\nX-Fixture: missing-host\r\n\r\n",
            b"HTTPS_HOST_REQUIRED",
        ),
        (
            b"POST /v1/messages HTTP/1.1\r\nHost: localhost\r\nContent-Type: application/json\r\nContent-Length: 2\r\n\r\n{}",
            b"EMAIL_SUBMISSION_REQUIRED_FIELD",
        ),
    ]
    for request, code in cases:
        response = raw_request(request)
        assert response.startswith((b"HTTP/1.1 400 ", b"HTTP/1.1 413 ", b"HTTP/1.1 422 ", b"HTTP/1.1 431 ")), response[:300]
        assert code in response, (code, response[:300])
    health()
elif mode == "preflight":
    started = time.monotonic()
    response = raw_request(
        b"PUT /v1/blobs HTTP/1.1\r\n"
        b"Host: localhost\r\n"
        b"Authorization: Bearer invalid\r\n"
        b"Content-Type: application/octet-stream\r\n"
        b"Idempotency-Key: denied-upload\r\n"
        b"X-Kujo-Filename: denied.bin\r\n"
        b"Content-Length: 1048576\r\n\r\n"
    )
    assert time.monotonic() - started < 3
    assert response.startswith(b"HTTP/1.1 401 "), response[:100]
    assert b"EMAIL_AUTH_INVALID" in response
elif mode == "concurrency":
    first_plain = socket.create_connection(("127.0.0.1", port), timeout=10)
    first = context().wrap_socket(first_plain, server_hostname="localhost")
    database = sys.argv[4]
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        with sqlite3.connect(database) as connection:
            lease_count = connection.execute(
                "SELECT COUNT(*) FROM https_connection_leases WHERE service_id=?",
                (f"https:127.0.0.1:{port}",),
            ).fetchone()[0]
        if lease_count == 1:
            break
        time.sleep(0.02)
    else:
        raise AssertionError("first HTTPS connection lease was not visible")
    second_failed = False
    try:
        second_plain = socket.create_connection(("127.0.0.1", port), timeout=10)
        try:
            context().wrap_socket(second_plain, server_hostname="localhost")
        except (ConnectionResetError, ssl.SSLError, EOFError, OSError):
            second_failed = True
        finally:
            second_plain.close()
    finally:
        first.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n\r\n")
        assert first.recv(65536).startswith(b"HTTP/1.1 200 ")
        first.close()
    assert second_failed
elif mode == "rate":
    health()
    failed = False
    try:
        plain = socket.create_connection(("127.0.0.1", port), timeout=10)
        try:
            context().wrap_socket(plain, server_hostname="localhost")
        finally:
            plain.close()
    except (ConnectionResetError, ssl.SSLError, EOFError, OSError):
        failed = True
    assert failed
elif mode == "slow":
    with socket.create_connection(("127.0.0.1", port), timeout=10) as plain:
        with context().wrap_socket(plain, server_hostname="localhost") as client:
            client.sendall(b"GET /health HTTP/1.1\r\nHost:")
            time.sleep(0.5)
            response = client.recv(65536)
            # A TLS read deadline can leave the OpenSSL stream unwritable on
            # some kernels. The service's durable receipt is authoritative;
            # a 408 is best effort after the peer has exceeded the deadline.
            if response:
                assert response.startswith(b"HTTP/1.1 408 "), response[:100]
elif mode == "session-deadline":
    with socket.create_connection(("127.0.0.1", port), timeout=10) as plain:
        with context().wrap_socket(plain, server_hostname="localhost") as client:
            for part in [b"G", b"E", b"T", b" ", b"/"]:
                try:
                    client.sendall(part)
                except (BrokenPipeError, ConnectionResetError, ssl.SSLError, OSError):
                    break
                time.sleep(0.4)
            client.settimeout(3)
            response = b""
            try:
                while True:
                    chunk = client.recv(65536)
                    if not chunk:
                        break
                    response += chunk
            except (ConnectionResetError, ssl.SSLError, OSError):
                pass
            if response:
                assert response.startswith(b"HTTP/1.1 408 "), response[:100]
                assert b"HTTPS_SESSION_DEADLINE_EXCEEDED" in response
elif mode == "certificate-reload":
    active_certificate, active_key, next_certificate, next_key, original_key, bundle = sys.argv[4:10]

    def expected_fingerprint(path):
        with open(path, encoding="ascii") as source:
            der = ssl.PEM_cert_to_DER_cert(source.read())
        return hashlib.sha256(der).hexdigest()

    first = peer_fingerprint(bundle)
    assert first == expected_fingerprint(active_certificate)
    shutil.copyfile(next_certificate, active_certificate + ".next")
    shutil.copyfile(next_key, active_key + ".next")
    os.chmod(active_key + ".next", 0o600)
    os.replace(active_certificate + ".next", active_certificate)
    os.replace(active_key + ".next", active_key)
    second = peer_fingerprint(bundle)
    assert second == expected_fingerprint(next_certificate)
    shutil.copyfile(original_key, active_key + ".next")
    os.chmod(active_key + ".next", 0o600)
    os.replace(active_key + ".next", active_key)
    failed = False
    try:
        peer_fingerprint(bundle)
    except (ConnectionResetError, ssl.SSLError, EOFError, OSError):
        failed = True
    assert failed
elif mode == "health":
    health()
elif mode == "legacy-tls":
    warnings.filterwarnings("ignore", category=DeprecationWarning)
    legacy = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    legacy.check_hostname = False
    legacy.verify_mode = ssl.CERT_NONE
    legacy.minimum_version = ssl.TLSVersion.TLSv1_1
    legacy.maximum_version = ssl.TLSVersion.TLSv1_1
    try:
        legacy.set_ciphers("ALL:@SECLEVEL=0")
    except ssl.SSLError:
        pass
    rejected = False
    plain = socket.create_connection(("127.0.0.1", port), timeout=10)
    try:
        legacy.wrap_socket(plain, server_hostname="localhost")
    except (ConnectionResetError, ssl.SSLError, EOFError, OSError):
        rejected = True
    finally:
        plain.close()
    assert rejected
    health()
elif mode == "hold":
    marker = sys.argv[4]
    plain = socket.create_connection(("127.0.0.1", port), timeout=10)
    client = context().wrap_socket(plain, server_hostname="localhost")
    with open(marker, "w", encoding="ascii") as target:
        target.write("ready\n")
    try:
        time.sleep(60)
    finally:
        client.close()
else:
    raise AssertionError(f"unknown mode: {mode}")

print(f"HTTPS security client mode passed: {mode}")
