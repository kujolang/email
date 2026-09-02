#!/usr/bin/env python3
"""Hold an authenticated partial HTTP upload open for crash-recovery tests."""

import argparse
import pathlib
import socket
import time


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--credential-file", required=True)
    args = parser.parse_args()
    credential = pathlib.Path(args.credential_file).read_text(encoding="utf-8").strip()
    request = (
        "PUT /v1/blobs HTTP/1.1\r\n"
        f"Host: 127.0.0.1:{args.port}\r\n"
        f"Authorization: Bearer {credential}\r\n"
        "Content-Type: application/octet-stream\r\n"
        "Content-Length: 10485760\r\n"
        "X-Kujo-Filename: interrupted.bin\r\n"
        "Idempotency-Key: interrupted-upload-1\r\n"
        "Connection: close\r\n\r\n"
    ).encode("ascii")
    with socket.create_connection(("127.0.0.1", args.port), timeout=5) as connection:
        connection.sendall(request)
        connection.sendall(b"u" * 1048576)
        time.sleep(60)


if __name__ == "__main__":
    main()
