#!/usr/bin/env python3
"""Bounded multi-session STARTTLS relay fixture for scheduler tests."""

import argparse
import base64
import json
import socket
import ssl
import time
from pathlib import Path


def read_line(reader, maximum=2048):
    line = reader.readline(maximum + 1)
    if len(line) > maximum or not line.endswith(b"\r\n"):
        raise RuntimeError("invalid or oversized SMTP line")
    return line


def serve_session(listener, context, username, password):
    connection, _ = listener.accept()
    connection.settimeout(5)
    connection.sendall(b"220 localhost Kujo Email fixture\r\n")
    reader = connection.makefile("rb")
    if not read_line(reader).upper().startswith(b"EHLO "):
        raise RuntimeError("expected EHLO")
    connection.sendall(b"250-localhost\r\n250-PIPELINING\r\n250 STARTTLS\r\n")
    if read_line(reader).upper() != b"STARTTLS\r\n":
        raise RuntimeError("expected STARTTLS")
    connection.sendall(b"220 2.0.0 Ready to start TLS\r\n")
    reader.close()

    secure = context.wrap_socket(connection, server_side=True)
    secure.settimeout(5)
    reader = secure.makefile("rb")
    if not read_line(reader).upper().startswith(b"EHLO "):
        raise RuntimeError("expected secure EHLO")
    secure.sendall(b"250-localhost\r\n250-AUTH LOGIN\r\n250 8BITMIME\r\n")
    if read_line(reader).upper() != b"AUTH LOGIN\r\n":
        raise RuntimeError("expected AUTH LOGIN")
    secure.sendall(b"334 VXNlcm5hbWU6\r\n")
    supplied_username = base64.b64decode(read_line(reader).strip(), validate=True).decode("utf-8")
    secure.sendall(b"334 UGFzc3dvcmQ6\r\n")
    supplied_password = base64.b64decode(read_line(reader).strip(), validate=True).decode("utf-8")
    if supplied_username != username or supplied_password != password:
        secure.sendall(b"535 5.7.8 Authentication credentials invalid\r\n")
        raise RuntimeError("relay authentication failed")
    secure.sendall(b"235 2.7.0 Authentication successful\r\n")

    mail_from = read_line(reader)
    if not mail_from.upper().startswith(b"MAIL FROM:<") or b"BODY=" not in mail_from.upper():
        raise RuntimeError("expected MAIL FROM with BODY")
    secure.sendall(b"250 2.1.0 Sender accepted\r\n")
    if not read_line(reader).upper().startswith(b"RCPT TO:<"):
        raise RuntimeError("expected RCPT TO")
    secure.sendall(b"250 2.1.5 Recipient accepted\r\n")
    if read_line(reader).upper() != b"DATA\r\n":
        raise RuntimeError("expected DATA")
    secure.sendall(b"354 End data with <CR><LF>.<CR><LF>\r\n")
    total = 0
    while True:
        line = read_line(reader, 1000)
        total += len(line)
        if total > 26_214_400:
            raise RuntimeError("message exceeds fixture limit")
        if line == b".\r\n":
            break
    secure.sendall(b"250 2.0.0 Message accepted\r\n")
    if read_line(reader).upper() != b"QUIT\r\n":
        raise RuntimeError("expected QUIT")
    secure.sendall(b"221 2.0.0 Bye\r\n")
    reader.close()
    secure.close()
    return {"authenticated": True, "bytes": total}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port-file", required=True)
    parser.add_argument("--cert", required=True)
    parser.add_argument("--key", required=True)
    parser.add_argument("--transcript", required=True)
    parser.add_argument("--sessions", required=True, type=int)
    parser.add_argument("--accept-timeout-seconds", type=int, default=60)
    parser.add_argument("--ready-file", help="Begin acceptance only after fixture setup publishes this file")
    parser.add_argument("--setup-timeout-seconds", type=int, default=180)
    parser.add_argument("--auth-username", required=True)
    parser.add_argument("--auth-password", required=True)
    args = parser.parse_args()
    if args.sessions < 1 or args.sessions > 32:
        raise RuntimeError("sessions must be between 1 and 32")
    if args.accept_timeout_seconds < 1 or args.accept_timeout_seconds > 300:
        raise RuntimeError("accept timeout must be between 1 and 300 seconds")
    if args.setup_timeout_seconds < 1 or args.setup_timeout_seconds > 300:
        raise RuntimeError("setup timeout must be between 1 and 300 seconds")

    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(args.cert, args.key)
    listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", 0))
    listener.listen(args.sessions)
    listener.settimeout(args.accept_timeout_seconds)
    Path(args.port_file).write_text(str(listener.getsockname()[1]), encoding="ascii")
    results = []
    try:
        if args.ready_file:
            deadline = time.monotonic() + args.setup_timeout_seconds
            while not Path(args.ready_file).is_file():
                if time.monotonic() >= deadline:
                    raise TimeoutError("fixture setup did not become ready")
                time.sleep(0.02)
        for _ in range(args.sessions):
            results.append(serve_session(listener, context, args.auth_username, args.auth_password))
    finally:
        listener.close()
    Path(args.transcript).write_text(
        json.dumps({"sessions": results}, sort_keys=True) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()
