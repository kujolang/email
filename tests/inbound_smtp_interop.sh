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
    echo "inbound SMTP fixture retained: ${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" init other.test --tenant tenant-b >/dev/null
port="$(python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
)"
"${repo_dir}/bin/kujo-email" server smtp-inbound \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 2 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 15000 --write-timeout-ms 15000 >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}/cert.pem" <<'PY'
import smtplib
import socket
import ssl
import sys
import time

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])

def recv_reply(sock):
    data = b""
    while not data.endswith(b"\r\n"):
        data += sock.recv(4096)
    return data

raw = None
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        raw = socket.create_connection(("localhost", port), timeout=15)
        break
    except OSError:
        time.sleep(0.05)
if raw is None:
    raise SystemExit("SMTP fixture did not accept the SMTPUTF8 test connection")
assert recv_reply(raw).startswith(b"220 ")
raw.sendall(b"EHLO client.example.net\r\n")
capabilities = recv_reply(raw)
while not capabilities.splitlines()[-1].startswith(b"250 "):
    capabilities += recv_reply(raw)
assert b"SMTPUTF8" not in capabilities
raw.sendall("MAIL FROM:<séndér@remote.test>\r\n".encode())
assert recv_reply(raw).startswith(b"550 5.6.7 SMTP_SMTPUTF8_UNSUPPORTED")
raw.sendall(b"MAIL FROM:<sender@remote.test> SMTPUTF8\r\n")
assert recv_reply(raw).startswith(b"550 5.6.7 SMTP_SMTPUTF8_UNSUPPORTED")
raw.sendall(b"MAIL FROM:<sender@remote.test>\r\n")
assert recv_reply(raw).startswith(b"250 ")
raw.sendall("RCPT TO:<réceiver@example.com>\r\n".encode())
assert recv_reply(raw).startswith(b"553 5.6.7 SMTP_SMTPUTF8_UNSUPPORTED")
raw.sendall(b"QUIT\r\n")
assert recv_reply(raw).startswith(b"221 ")
raw.close()

client = None
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        client = smtplib.SMTP("localhost", port, timeout=15)
        break
    except OSError:
        time.sleep(0.05)
if client is None:
    raise SystemExit("SMTP fixture did not accept a connection")
code, capabilities = client.ehlo("client.example.net")
assert code == 250 and client.has_extn("starttls")
code, _ = client.starttls(context=context)
assert code == 220
code, _ = client.ehlo("client.example.net")
assert code == 250
code, _ = client.mail("sender@remote.test", options=["SIZE=512", "BODY=7BIT"])
assert code == 250
code, _ = client.rcpt("victim@external.test")
assert code == 550
assert client.rset()[0] == 250
message = (
    "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
    "From: sender@remote.test\r\n"
    "To: user@example.com\r\n"
    "Subject: Inbound fixture\r\n"
    "MIME-Version: 1.0\r\n"
    "Content-Type: text/plain; charset=UTF-8\r\n"
    "\r\n"
    "hostile input remained bounded\r\n"
)
assert client.mail("sender@remote.test")[0] == 250
assert client.rcpt("user@example.com")[0] == 250
assert client.rcpt("other@other.test")[0] == 250
code, response = client.data(message)
assert code == 554 and b"SMTP_CROSS_TENANT_TRANSACTION_DENIED" in response
assert client.rset()[0] == 250
refused = client.sendmail("sender@remote.test", ["user@example.com"], message)
assert refused == {}
client.quit()
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
rg -q '"accepted_messages": 1' "${fixture_dir}/server.json"
rg -q '127.0.0.1:' "${fixture_dir}/server.json"

inbound_list="$("${repo_dir}/bin/kujo-email" inbound list)"
rg -q '"body_included": false' <<<"${inbound_list}"
rg -q '"state": "RECEIVED"' <<<"${inbound_list}"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["messages"][0]["id"])' <<<"${inbound_list}")"
inbound_show="$("${repo_dir}/bin/kujo-email" inbound show "${message_id}")"
rg -q '"body_included": false' <<<"${inbound_show}"
rg -q '"body_sha256":' <<<"${inbound_show}"
rg -q 'evidence:inbound:' <<<"${inbound_show}"
if rg -q 'hostile input remained bounded' <<<"${inbound_show}"; then exit 1; fi
raw_file="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT raw_path FROM inbound_messages WHERE id='${message_id}';")"
test -f "${raw_file}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${raw_file}")" = "600"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${fixture_dir}/state/smtp-spool")" = "700"
test "$(find "${fixture_dir}/state/smtp-spool" -type f -name '.kujo-private-spool-*.tmp' | wc -l | tr -d ' ')" = "0"

echo "inbound SMTP interoperability tests: 31 passed"
