import concurrent.futures
import hashlib
import http.client
import json
import socket
import ssl
import sys


port = int(sys.argv[1])
certificate = sys.argv[2]
credential = sys.argv[3]


def context():
    value = ssl.create_default_context(cafile=certificate)
    value.minimum_version = ssl.TLSVersion.TLSv1_2
    return value


def request(method, path, body=b"", headers=None):
    client = http.client.HTTPSConnection("localhost", port, context=context(), timeout=75)
    supplied = dict(headers or {})
    client.request(method, path, body=body, headers=supplied)
    negotiated_tls = client.sock.version() if client.sock is not None else ""
    response = client.getresponse()
    payload = response.read()
    result = {
        "status": response.status,
        "headers": {name.lower(): value for name, value in response.getheaders()},
        "body": payload,
        "tls": negotiated_tls,
    }
    client.close()
    return result


def raw_transfer_encoding():
    with socket.create_connection(("127.0.0.1", port), timeout=10) as plain:
        with context().wrap_socket(plain, server_hostname="localhost") as client:
            client.sendall(
                b"POST /v1/messages HTTP/1.1\r\n"
                b"Host: localhost\r\n"
                b"Transfer-Encoding: chunked\r\n\r\n0\r\n\r\n"
            )
            data = b""
            while True:
                chunk = client.recv(65536)
                if not chunk:
                    break
                data += chunk
    assert data.startswith(b"HTTP/1.1 400 "), data[:100]
    assert b"HTTPS_TRANSFER_ENCODING_DENIED" in data
    return {"status": 400, "headers": {}, "body": data, "tls": "TLS"}


message = json.dumps(
    {
        "kind": "transactional",
        "from": "billing@example.com",
        "to": ["customer@example.net"],
        "subject": "HTTPS receipt",
        "text": "Thanks",
    },
    separators=(",", ":"),
).encode()


def send(index):
    return request(
        "POST",
        "/v1/messages",
        message,
        {
            "Authorization": f"Bearer {credential}",
            "Content-Type": "application/json",
            "Idempotency-Key": f"https-message-{index}",
            "X-Request-Id": f"https-request-{index}",
        },
    )


upload_body = (b"kujo-https-upload\n" * 65536)[:1048576]


def upload():
    return request(
        "PUT",
        "/v1/blobs",
        upload_body,
        {
            "Authorization": f"Bearer {credential}",
            "Content-Type": "application/octet-stream",
            "Idempotency-Key": "https-upload-1",
            "X-Kujo-Filename": "evidence.bin",
        },
    )


jobs = [
    lambda: request("GET", "/health"),
    lambda: request(
        "POST",
        "/v1/messages",
        message,
        {"Content-Type": "application/json", "Idempotency-Key": "unauthorized"},
    ),
    lambda: send(1),
    lambda: send(2),
    upload,
    raw_transfer_encoding,
]

with concurrent.futures.ThreadPoolExecutor(max_workers=len(jobs)) as executor:
    results = list(executor.map(lambda job: job(), jobs))

assert results[0]["status"] == 200
assert json.loads(results[0]["body"])["data"]["result"]["status"] == "ok"
assert results[1]["status"] == 401
assert b"EMAIL_AUTH_REQUIRED" in results[1]["body"]
for result in results[2:4]:
    assert result["status"] == 202, result["body"]
    assert result["headers"]["strict-transport-security"] == "max-age=31536000"
    assert result["tls"] in ("TLSv1.2", "TLSv1.3")
assert results[4]["status"] == 201, results[4]["body"]
uploaded = json.loads(results[4]["body"])["data"]["result"]
assert uploaded["size"] == len(upload_body)
assert uploaded["sha256"] == hashlib.sha256(upload_body).hexdigest()
assert uploaded["content_included"] is False
assert results[5]["status"] == 400

print("concurrent HTTPS client checks: 20 passed")
