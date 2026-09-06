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
    printf 'implicit TLS submission fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-04T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
credential_out="$("${repo_dir}/bin/kujo-email" credential create --name implicit-submission \
  --scopes email:send:transactional --secret-output-file "${fixture_dir}/credential.secret" --apply)"
credential_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["credential_id"])' <<<"${credential_out}")"
credential_secret="$(<"${fixture_dir}/credential.secret")"

invalid_inbound="$("${repo_dir}/bin/kujo-email" server smtp-inbound --implicit-tls \
  --host 127.0.0.1 --port 465 --max-connections 1 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem")"
rg -q 'SMTP_FIXTURE_SERVER_CONFIG_INVALID' <<<"${invalid_inbound}"

port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
"${repo_dir}/bin/kujo-email" server smtp-submission --implicit-tls \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 2 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 15000 --write-timeout-ms 15000 >"${fixture_dir}/fixture-server.json" 2>"${fixture_dir}/fixture-server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}/cert.pem" "${credential_id}" "${credential_secret}" <<'PY'
import smtplib
import socket
import ssl
import sys
import time

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])
credential_id, credential_secret = sys.argv[3:]

plain = None
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        plain = socket.create_connection(("localhost", port), timeout=15)
        break
    except OSError:
        time.sleep(0.05)
assert plain is not None
plain.sendall(b"EHLO cleartext.example\r\n")
plain.settimeout(15)
try:
    leaked = plain.recv(1024)
except (ConnectionResetError, socket.timeout):
    leaked = b""
assert not leaked.startswith(b"220 "), leaked
plain.close()

client = None
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        client = smtplib.SMTP_SSL("localhost", port, timeout=15, context=context)
        break
    except OSError:
        time.sleep(0.05)
assert client is not None
code, _ = client.ehlo("implicit.example")
assert code == 250
assert client.has_extn("auth")
assert not client.has_extn("starttls")
client.login(credential_id, credential_secret)
message = (
    "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
    "From: billing@example.com\r\n"
    "To: customer@external.test\r\n"
    "Subject: Implicit TLS submission\r\n"
    "MIME-Version: 1.0\r\n"
    "Content-Type: text/plain; charset=UTF-8\r\n"
    "Content-Transfer-Encoding: 7bit\r\n"
    "\r\n"
    "submitted over TLS from the first octet\r\n"
)
assert client.sendmail("billing@example.com", ["customer@external.test"], message) == {}
client.quit()
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/fixture-server.json"
rg -q 'SMTP_IMPLICIT_TLS_NEGOTIATION_FAILED' "${fixture_dir}/fixture-server.json"
rg -q '"transport": "implicit_tls"' "${fixture_dir}/fixture-server.json"
rg -q '"protocol": "TLSv1.[23]"' "${fixture_dir}/fixture-server.json"
rg -q '"accepted_messages": 1' "${fixture_dir}/fixture-server.json"

service_port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-submission-service --implicit-tls \
  --host 127.0.0.1 --port "${service_port}" --smtp-host mail.example.com \
  --max-connections 1 --max-concurrency 1 --collect-results \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 15000 --write-timeout-ms 15000 >"${fixture_dir}/service.json" 2>"${fixture_dir}/service.err" &
server_pid="$!"

python3 - "${service_port}" "${fixture_dir}/cert.pem" "${credential_id}" "${credential_secret}" <<'PY'
import smtplib, ssl, sys, time
port = int(sys.argv[1]); context = ssl.create_default_context(cafile=sys.argv[2])
client = None
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        client = smtplib.SMTP_SSL("localhost", port, timeout=15, context=context)
        break
    except OSError:
        time.sleep(0.05)
assert client is not None
assert client.ehlo("service.example")[0] == 250
assert client.has_extn("auth") and not client.has_extn("starttls")
client.login(sys.argv[3], sys.argv[4])
message = "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: billing@example.com\r\nTo: second@external.test\r\nSubject: Service implicit TLS\r\n\r\nsecure service\r\n"
assert client.sendmail("billing@example.com", ["second@external.test"], message) == {}
client.quit()
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_SERVICE_COMPLETE' "${fixture_dir}/service.json"
rg -q '"transport": "implicit_tls"' "${fixture_dir}/service.json"
rg -q '"protocol": "TLSv1.[23]"' "${fixture_dir}/service.json"
rg -q '"accepted_messages": 1' "${fixture_dir}/service.json"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1]))["data"],json.load(open(sys.argv[2])))' "${fixture_dir}/service.json" "${repo_dir}/schemas/smtp-service.schema.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM smtp_submissions;')" = "2"
if rg -q "${credential_secret}" "${fixture_dir}/fixture-server.json" "${fixture_dir}/fixture-server.err" "${fixture_dir}/service.json" "${fixture_dir}/service.err"; then exit 1; fi

printf 'implicit TLS SMTP submission tests: 27 passed\n'
