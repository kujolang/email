#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" == "1" ]]; then
    echo "streaming SMTP fixture retained: ${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1

port="$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
)"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" server smtp-inbound \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 4 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 120000 --write-timeout-ms 120000 \
  >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}/cert.pem" "${fixture_dir}/state" "${fixture_dir}/expected-large.eml" <<'PY'
from pathlib import Path
import hashlib
import smtplib
import ssl
import sys
import time

port = int(sys.argv[1])
certificate = sys.argv[2]
state_dir = Path(sys.argv[3])
expected_path = Path(sys.argv[4])
context = ssl.create_default_context(cafile=certificate)

def connect():
    client = None
    for _ in range(600):
        try:
            client = smtplib.SMTP("localhost", port, timeout=10)
            break
        except OSError:
            time.sleep(0.025)
    if client is None:
        raise AssertionError("SMTP fixture did not accept a connection")
    assert client.ehlo("stream.example.net")[0] == 250
    assert client.starttls(context=context)[0] == 220
    assert client.ehlo("stream.example.net")[0] == 250
    client.sock.settimeout(120)
    return client

header_lines = [
    "Date: Fri, 21 Nov 1997 09:55:06 -0600",
    "From: sender@remote.test",
    "To: user@example.com",
    "Subject: Streamed inbound fixture",
    "MIME-Version: 1.0",
    "Content-Type: text/plain; charset=UTF-8",
    "",
]
body_lines = [("line-%05d-" % i) + ("x" * 880) for i in range(4700)]
all_lines = header_lines + body_lines
expected = "\r\n".join(all_lines).encode()
assert 4_000_000 < len(expected) < 5_000_000
expected_path.write_bytes(expected)

client = connect()
assert client.mail("sender@remote.test")[0] == 250
assert client.rcpt("user@example.com")[0] == 250
assert client.docmd("DATA")[0] == 354
split_at = len(all_lines) // 2
first = ("\r\n".join(all_lines[:split_at]) + "\r\n").encode()
second = ("\r\n".join(all_lines[split_at:]) + "\r\n.\r\n").encode()
client.sock.sendall(first)

deadline = time.time() + 5
observed_temp = None
while time.time() < deadline:
    candidates = list((state_dir / "smtp-spool").glob(".kujo-private-spool-*.tmp"))
    if candidates and candidates[0].stat().st_size > 1_000_000:
        observed_temp = candidates[0]
        break
    time.sleep(0.025)
assert observed_temp is not None, "DATA was not spooled before terminator"
assert not list((state_dir / "smtp-spool").glob("em_smtp_spool_*.eml"))

client.sock.sendall(second)
code, response = client.getreply()
assert code == 250, (code, response)
assert client.quit()[0] == 221

too_long = connect()
assert too_long.mail("sender@remote.test")[0] == 250
assert too_long.rcpt("user@example.com")[0] == 250
assert too_long.docmd("DATA")[0] == 354
too_long.sock.sendall(("x" * 999 + "\r\n").encode())
code, response = too_long.getreply()
assert code == 554 and b"SMTP_DATA_LINE_TOO_LONG" in response
too_long.close()

pipelined = connect()
assert pipelined.mail("sender@remote.test")[0] == 250
assert pipelined.rcpt("user@example.com")[0] == 250
assert pipelined.docmd("DATA")[0] == 354
pipelined.sock.sendall(
    b"Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
    b"From: sender@remote.test\r\n"
    b"To: user@example.com\r\n"
    b"Subject: Pipelined terminator\r\n"
    b"Content-Type: text/plain\r\n\r\n"
    b"..hidden\r\n.\r\nQUIT\r\n"
)
assert pipelined.getreply()[0] == 250
assert pipelined.getreply()[0] == 221
pipelined.close()

binary = connect()
assert binary.mail("sender@remote.test")[0] == 250
assert binary.rcpt("user@example.com")[0] == 250
assert binary.docmd("DATA")[0] == 354
binary.sock.sendall(
    b"Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
    b"From: sender@remote.test\r\n"
    b"To: user@example.com\r\n"
    b"Subject: Binary framing\r\n"
    b"Content-Type: application/octet-stream\r\n\r\n"
    b"raw-\xff-octet\r\n.\r\n"
)
code, response = binary.getreply()
assert code == 554 and b"MIME_7BIT_OCTET_INVALID" in response, (code, response)
binary.sock.sendall(b"NO\xffOP\r\n")
code, response = binary.getreply()
assert code == 500 and b"SMTP_COMMAND_OCTETS_INVALID" in response, (code, response)
binary.close()

expected_path.with_suffix(".sha256").write_text(hashlib.sha256(expected).hexdigest())
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
test "$(python3 - "${fixture_dir}/server.json" <<'PY'
import json
import sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
print(sum(item["accepted_messages"] for item in payload["data"]["connections"]))
PY
)" = "2"
test ! -s "${fixture_dir}/server.err"

large_path="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT raw_path FROM inbound_messages ORDER BY message_size DESC LIMIT 1;")"
large_hash="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT message_sha256 FROM inbound_messages ORDER BY message_size DESC LIMIT 1;")"
expected_hash="$(cat "${fixture_dir}/expected-large.sha256")"
test -f "${large_path}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${large_path}")" = "600"
test "${large_hash}" = "${expected_hash}"
cmp "${fixture_dir}/expected-large.eml" "${large_path}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${fixture_dir}/state/smtp-spool")" = "700"
test "$(find "${fixture_dir}/state/smtp-spool" -type f -name '.kujo-private-spool-*.tmp' | wc -l | tr -d ' ')" = "0"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM inbound_messages;')" = "3"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE state = 'RECEIVED' AND raw_path != '';")" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE state = 'REJECTED' AND raw_path = '' AND mime_json LIKE '%MIME_7BIT_OCTET_INVALID%';")" = "1"
dot_path="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT raw_path FROM inbound_messages WHERE state = 'RECEIVED' ORDER BY message_size ASC LIMIT 1;")"
rg -q '^\.hidden$' "${dot_path}"

echo "streaming SMTP DATA tests: 26 passed"
