#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-inbound-mime.XXXXXX")"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" == "1" ]]; then
    printf 'inbound MIME fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-02T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1

port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/tls-key.pem" -out "${fixture_dir}/tls-cert.pem" >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/tls-key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" server smtp-inbound \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 8 \
  --certificate-path "${fixture_dir}/tls-cert.pem" --private-key-path "${fixture_dir}/tls-key.pem" \
  --now-epoch 1788307200 --read-timeout-ms 5000 --write-timeout-ms 5000 \
  >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}/tls-cert.pem" <<'PY'
from base64 import b64encode
import smtplib
import ssl
import sys
import time

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])

def encoded(payload):
    raw = b64encode(payload).decode("ascii")
    return "\r\n".join(raw[i:i + 76] for i in range(0, len(raw), 76))

def deliver(payload, expected, body_option=None):
    client = None
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        try:
            client = smtplib.SMTP("localhost", port, timeout=5)
            break
        except OSError:
            time.sleep(0.05)
    assert client is not None
    code, capabilities = client.ehlo("client.example.net")
    assert code == 250 and b"8BITMIME" in capabilities
    assert client.starttls(context=context)[0] == 220
    code, capabilities = client.ehlo("client.example.net")
    assert code == 250 and b"8BITMIME" in capabilities
    options = [] if body_option is None else [body_option]
    assert client.mail("sender@example.net", options=options)[0] == 250
    assert client.rcpt("user@example.com")[0] == 250
    date = b"Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n" if isinstance(payload, bytes) else "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
    code, response = client.data(date + payload)
    assert code == expected, (code, response, expected)
    client.quit()

deliver(
    "From: sender@example.net\r\nTo: user@example.com\r\nSubject: safe\r\n"
    "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n"
    + encoded("safe café body".encode("utf-8")),
    250,
)
deliver(
    b"From: sender@example.net\r\nTo: user@example.com\r\nSubject: eight bit\r\n"
    b"Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: 8bit\r\n\r\n"
    + "café".encode("utf-8"),
    250,
    "BODY=8BITMIME",
)
deliver(
    "From: sender@example.net\r\nTo: user@example.com\r\nSubject: executable\r\n"
    "Content-Type: application/octet-stream\r\nContent-Transfer-Encoding: base64\r\n\r\n"
    + encoded(b"MZ" + b"\x00" * 30),
    250,
)
deliver(
    "From: sender@example.net\r\nTo: user@example.com\r\nSubject: malformed\r\n"
    "Content-Type: text/plain\r\nContent-Transfer-Encoding: base64\r\n\r\nAAAA=bad",
    554,
)
deliver(
    "From: sender@example.net\r\nTo: user@example.com\r\nSubject: invalid utf8\r\n"
    "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n/w==",
    554,
)
deliver(
    ("From: sender@example.net\r\nTo: user@example.com\r\nSubject: café\r\n"
     "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: 7bit\r\n\r\nbody").encode("utf-8"),
    554,
)
deliver(
    "From: sender@example.net\r\nTo: user@example.com\r\nSubject: latin1\r\n"
    "Content-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n"
    "caf=E9",
    250,
)
deliver(
    "From: sender@example.net\r\nTo: user@example.com\r\nSubject: invalid shift jis\r\n"
    "Content-Type: text/plain; charset=shift_jis\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n"
    "=82",
    554,
)
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
db="${fixture_dir}/state/email.db"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages;")" = "8"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE state='RECEIVED' AND json_extract(mime_json,'$.content_policy')='accept';")" = "3"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE state='QUARANTINED' AND json_extract(mime_json,'$.content_policy')='quarantine';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE state='REJECTED' AND raw_path='';")" = "4"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM events WHERE event_type='email.quarantined' AND reason_code='SMTP_MIME_CONTENT_QUARANTINE';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM events WHERE event_type='email.rejected' AND reason_code IN ('MIME_TRANSFER_DECODE_FAILED','MIME_TEXT_UTF8_INVALID','MIME_TEXT_CHARSET_INVALID','MIME_SMTPUTF8_HEADER_UNSUPPORTED');")" = "4"
test "$(find "${fixture_dir}/state/smtp-spool" -type f -name '*.eml' | wc -l | tr -d ' ')" = "4"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE mime_json LIKE '%prefix%' OR mime_json LIKE '%safe café body%';")" = "0"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE state='RECEIVED' AND length(json_extract(mime_json,'$.decoded_sha256'))=64 AND json_extract(mime_json,'$.decoded_size')=15;")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE state='RECEIVED' AND json_extract(mime_json,'$.text_charset')='iso-8859-1' AND json_extract(mime_json,'$.text_utf8_size')=5 AND length(json_extract(mime_json,'$.text_utf8_sha256'))=64 AND json_extract(mime_json,'$.text_body_included')=0;")" = "1"

printf 'inbound MIME policy tests: 20 passed\n'
