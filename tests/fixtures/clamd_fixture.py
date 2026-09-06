#!/usr/bin/env python3
"""Bounded deterministic clamd INSTREAM fixture; not a malware engine."""

import argparse
import hashlib
import json
import socket
import struct


def receive_exact(connection: socket.socket, size: int) -> bytes:
    value = bytearray()
    while len(value) < size:
        chunk = connection.recv(size - len(value))
        if not chunk:
            raise RuntimeError("fixture client disconnected")
        value.extend(chunk)
    return bytes(value)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--connections", type=int, default=1)
    parser.add_argument("--evidence", required=True)
    arguments = parser.parse_args()

    listener = socket.socket()
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", arguments.port))
    listener.listen(min(arguments.connections, 16))
    with open(arguments.evidence, "w", encoding="utf-8") as evidence:
        for _ in range(arguments.connections):
            connection, _peer = listener.accept()
            connection.settimeout(5)
            # TCP may coalesce the command and the first length-prefixed frame.
            # Consume exactly the command bytes so the frame remains unread.
            if receive_exact(connection, len(b"zINSTREAM\0")) != b"zINSTREAM\0":
                raise RuntimeError("unexpected clamd command")
            body = bytearray()
            while True:
                size = struct.unpack("!I", receive_exact(connection, 4))[0]
                if size == 0:
                    break
                if size > 65_536:
                    raise RuntimeError("oversized fixture frame")
                body.extend(receive_exact(connection, size))
            if b"Subject: infected" in body:
                response = b"stream: Eicar-Test-Signature FOUND\0"
                outcome = "detected"
            elif b"Subject: invalid scanner" in body:
                response = b"untrusted response\0"
                outcome = "invalid"
            else:
                response = b"stream: OK\0"
                outcome = "clean"
            connection.sendall(response)
            connection.close()
            evidence.write(json.dumps({"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest(), "outcome": outcome}, sort_keys=True) + "\n")
            evidence.flush()
    listener.close()


if __name__ == "__main__":
    main()
