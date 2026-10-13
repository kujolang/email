#!/usr/bin/env python3
"""Bounded, single-session STARTTLS SMTP interoperability fixture."""

import argparse
import base64
import hashlib
import hmac
import json
import socket
import ssl
import time
from email import policy
from email.parser import BytesParser
from pathlib import Path
from smtp_fixture_setup import wait_for_setup


def read_line(reader, maximum=2048):
    line = reader.readline(maximum + 1)
    if len(line) > maximum or not line.endswith(b"\r\n"):
        raise RuntimeError("invalid or oversized SMTP line")
    return line


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port-file", required=True)
    parser.add_argument("--cert", required=True)
    parser.add_argument("--key", required=True)
    parser.add_argument("--transcript", required=True)
    parser.add_argument("--connection-established")
    parser.add_argument("--ready-file", help="Begin acceptance after fixture configuration is complete")
    parser.add_argument("--setup-timeout-seconds", type=int, default=180)
    parser.add_argument("--accept-timeout-seconds", type=int, default=60)
    parser.add_argument("--omit-starttls", action="store_true")
    parser.add_argument("--omit-8bitmime", action="store_true")
    parser.add_argument("--auth-username")
    parser.add_argument("--auth-password")
    parser.add_argument("--hang-before-mail-response")
    parser.add_argument("--hang-before-data-response")
    parser.add_argument("--hang-before-message-response")
    parser.add_argument("--hang-seconds", type=int, default=60)
    args = parser.parse_args()
    if args.accept_timeout_seconds < 1 or args.accept_timeout_seconds > 300:
        raise RuntimeError("accept timeout must be between 1 and 300 seconds")

    transcript = []
    listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", 0))
    listener.listen(1)
    listener.settimeout(args.accept_timeout_seconds)
    Path(args.port_file).write_text(str(listener.getsockname()[1]), encoding="ascii")
    wait_for_setup(args.ready_file, args.setup_timeout_seconds)
    connection, _ = listener.accept()
    if args.connection_established:
        Path(args.connection_established).write_text("CONNECTED\n", encoding="ascii")
    connection.settimeout(5)
    connection.sendall(b"220 localhost Kujo Email fixture\r\n")
    reader = connection.makefile("rb")
    line = read_line(reader)
    if not line.upper().startswith(b"EHLO "):
        raise RuntimeError("expected EHLO")
    transcript.append("EHLO")
    if args.omit_starttls:
        connection.sendall(b"250-localhost\r\n250 PIPELINING\r\n")
        if reader.read(1) != b"":
            raise RuntimeError("client continued after STARTTLS was unavailable")
        reader.close()
        connection.close()
        listener.close()
        Path(args.transcript).write_text(
            json.dumps({"commands": transcript, "starttls": False}, sort_keys=True) + "\n",
            encoding="utf-8",
        )
        return
    connection.sendall(b"250-localhost\r\n250-PIPELINING\r\n250 STARTTLS\r\n")
    if read_line(reader).upper() != b"STARTTLS\r\n":
        raise RuntimeError("expected STARTTLS")
    transcript.append("STARTTLS")
    connection.sendall(b"220 2.0.0 Ready to start TLS\r\n")
    reader.close()

    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(args.cert, args.key)
    secure = context.wrap_socket(connection, server_side=True)
    secure.settimeout(5)
    reader = secure.makefile("rb")

    line = read_line(reader)
    if not line.upper().startswith(b"EHLO "):
        raise RuntimeError("expected secure EHLO")
    transcript.append("EHLO_TLS")
    if args.auth_username is not None or args.auth_password is not None:
        if not args.auth_username or not args.auth_password:
            raise RuntimeError("both relay fixture credentials are required")
        secure.sendall(b"250-localhost\r\n250-AUTH LOGIN\r\n250 8BITMIME\r\n")
        if read_line(reader).upper() != b"AUTH LOGIN\r\n":
            raise RuntimeError("expected AUTH LOGIN")
        secure.sendall(b"334 VXNlcm5hbWU6\r\n")
        supplied_username = base64.b64decode(read_line(reader).strip(), validate=True).decode("utf-8")
        secure.sendall(b"334 UGFzc3dvcmQ6\r\n")
        supplied_password = base64.b64decode(read_line(reader).strip(), validate=True).decode("utf-8")
        if not hmac.compare_digest(supplied_username, args.auth_username) or not hmac.compare_digest(
            supplied_password, args.auth_password
        ):
            secure.sendall(b"535 5.7.8 Authentication credentials invalid\r\n")
            raise RuntimeError("relay authentication failed")
        transcript.append("AUTH_LOGIN")
        secure.sendall(b"235 2.7.0 Authentication successful\r\n")
    else:
        if args.omit_8bitmime:
            secure.sendall(b"250 localhost\r\n")
        else:
            secure.sendall(b"250-localhost\r\n250 8BITMIME\r\n")

    line = read_line(reader)
    if not line.upper().startswith(b"MAIL FROM:<"):
        raise RuntimeError("expected MAIL FROM")
    if b"BODY=" not in line.upper():
        raise RuntimeError("expected explicit BODY parameter")
    transcript.append("MAIL_FROM")
    envelope_from = line.split(b"<", 1)[1].split(b">", 1)[0].decode("ascii")
    if args.hang_before_mail_response:
        if args.hang_seconds < 1 or args.hang_seconds > 300:
            raise RuntimeError("hang seconds must be between 1 and 300")
        Path(args.hang_before_mail_response).write_text("MAIL_FROM\n", encoding="ascii")
        time.sleep(args.hang_seconds)
        raise RuntimeError("hang fixture unexpectedly resumed")
    secure.sendall(b"250 2.1.0 Sender accepted\r\n")

    line = read_line(reader)
    if not line.upper().startswith(b"RCPT TO:<"):
        raise RuntimeError("expected RCPT TO")
    transcript.append("RCPT_TO")
    envelope_to = line.split(b"<", 1)[1].split(b">", 1)[0].decode("ascii")
    secure.sendall(b"250 2.1.5 Recipient accepted\r\n")

    if read_line(reader).upper() != b"DATA\r\n":
        raise RuntimeError("expected DATA")
    transcript.append("DATA")
    if args.hang_before_data_response:
        if args.hang_seconds < 1 or args.hang_seconds > 300:
            raise RuntimeError("hang seconds must be between 1 and 300")
        Path(args.hang_before_data_response).write_text("DATA\n", encoding="ascii")
        time.sleep(args.hang_seconds)
        raise RuntimeError("hang fixture unexpectedly resumed")
    secure.sendall(b"354 End data with <CR><LF>.<CR><LF>\r\n")

    digest = hashlib.sha256()
    total = 0
    dkim_signature_present = False
    list_unsubscribe_present = False
    one_click_present = False
    visible_unsubscribe_present = False
    message_data = bytearray()
    in_headers = True
    while True:
        line = read_line(reader, 1000)
        total += len(line)
        if total > 26_214_400:
            raise RuntimeError("message exceeds fixture limit")
        digest.update(line)
        if line.lower().startswith(b"dkim-signature:"):
            dkim_signature_present = True
        if line.lower().startswith(b"list-unsubscribe:"):
            list_unsubscribe_present = True
        if line.lower() == b"list-unsubscribe-post: list-unsubscribe=one-click\r\n":
            one_click_present = True
        if line == b"\r\n":
            in_headers = False
        if line == b".\r\n":
            break
        if line.startswith(b".."):
            message_data.extend(line[1:])
        else:
            message_data.extend(line)
    parsed = BytesParser(policy=policy.default).parsebytes(bytes(message_data))
    attachment_hashes = []
    for part in parsed.walk():
        if part.get_content_disposition() in {"attachment", "inline"}:
            attachment_hashes.append(hashlib.sha256(part.get_payload(decode=True) or b"").hexdigest())
        if part.get_content_maintype() != "text" or part.is_multipart():
            continue
        try:
            decoded = part.get_content()
        except (LookupError, UnicodeError):
            decoded = part.get_payload(decode=True).decode("utf-8", errors="replace")
        normalized = decoded.lower()
        if "unsubscribe: http" in normalized or ">unsubscribe</a>" in normalized:
            visible_unsubscribe_present = True
    transcript.append("MESSAGE_DATA")
    if args.hang_before_message_response:
        if args.hang_seconds < 1 or args.hang_seconds > 300:
            raise RuntimeError("hang seconds must be between 1 and 300")
        Path(args.hang_before_message_response).write_text(
            json.dumps(
                {
                    "stage": "MESSAGE_DATA",
                    "wire_sha256": digest.hexdigest(),
                    "wire_bytes": total,
                    "envelope_from": envelope_from,
                    "envelope_to": envelope_to,
                },
                sort_keys=True,
            )
            + "\n",
            encoding="utf-8",
        )
        time.sleep(args.hang_seconds)
        raise RuntimeError("hang fixture unexpectedly resumed")
    secure.sendall(b"250 2.0.0 Message accepted\r\n")

    if read_line(reader).upper() != b"QUIT\r\n":
        raise RuntimeError("expected QUIT")
    transcript.append("QUIT")
    secure.sendall(b"221 2.0.0 Bye\r\n")
    reader.close()
    secure.close()
    listener.close()
    Path(args.transcript).write_text(
        json.dumps({"commands": transcript, "authenticated": args.auth_username is not None, "eight_bit_mime": not args.omit_8bitmime, "envelope_from": envelope_from, "envelope_to": envelope_to, "to_header": parsed.get("To", ""), "cc_header": parsed.get("Cc", ""), "bcc_header_present": parsed.get("Bcc") is not None, "attachment_hashes": attachment_hashes, "dkim_signature_present": dkim_signature_present, "list_unsubscribe_present": list_unsubscribe_present, "one_click_present": one_click_present, "visible_unsubscribe_present": visible_unsubscribe_present, "wire_sha256": digest.hexdigest()}, sort_keys=True) + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
