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
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1

port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
primary_out="$("${repo_dir}/bin/kujo-email" credential create --name smtp-primary \
  --scopes email:send:transactional --secret-output-file "${fixture_dir}/primary.secret" --apply)"
primary_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["credential_id"])' <<<"${primary_out}")"
primary_secret="$(<"${fixture_dir}/primary.secret")"
limited_out="$("${repo_dir}/bin/kujo-email" credential create --name smtp-limited \
  --scopes email:message:read-own --secret-output-file "${fixture_dir}/limited.secret" --apply)"
limited_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["credential_id"])' <<<"${limited_out}")"
limited_secret="$(<"${fixture_dir}/limited.secret")"
"${repo_dir}/bin/kujo-email" suppression add --recipient suppressed@external.test --reason complaint >/dev/null

"${repo_dir}/bin/kujo-email" server smtp-submission \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 4 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 5000 --write-timeout-ms 5000 >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}/cert.pem" "${primary_id}" "${primary_secret}" "${limited_id}" "${limited_secret}" "${fixture_dir}/state/email.db" <<'PY'
import smtplib
import ssl
import sqlite3
import sys
import time

port = int(sys.argv[1]); cert = sys.argv[2]
primary_id, primary_secret, limited_id, limited_secret, state_db = sys.argv[3:]
context = ssl.create_default_context(cafile=cert)

def connect():
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        try:
            return smtplib.SMTP("localhost", port, timeout=5)
        except OSError:
            time.sleep(0.05)
    raise AssertionError("SMTP submission fixture did not accept a connection")

client = connect()
assert client.ehlo("client.example.net")[0] == 250
assert not client.has_extn("auth")
assert client.mail("billing@example.com")[0] == 530
code, response = client.docmd("AUTH", "PLAIN AGJhZA==")
assert code == 538 and b"SMTP_AUTH_ENCRYPTION_REQUIRED" in response
client.quit()

client = connect(); client.ehlo(); client.starttls(context=context); client.ehlo()
assert client.has_extn("auth")
try:
    client.login(primary_id, "wrong-secret")
    raise AssertionError("invalid SMTP credential was accepted")
except smtplib.SMTPAuthenticationError as error:
    assert error.smtp_code == 535
client.quit()

client = connect(); client.ehlo(); client.starttls(context=context); client.ehlo()
try:
    client.login(limited_id, limited_secret)
    raise AssertionError("scope-limited SMTP credential was accepted")
except smtplib.SMTPAuthenticationError as error:
    assert error.smtp_code == 535
client.quit()

message = (
    "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
    "From: billing@example.com\r\n"
    "To: customer@external.test\r\n"
    "Subject: SMTP receipt\r\n"
    "MIME-Version: 1.0\r\n"
    "Content-Type: text/plain; charset=UTF-8\r\n"
    "Content-Transfer-Encoding: 7bit\r\n"
    "\r\n"
    "Thanks for your order\r\n"
)
client = connect(); client.ehlo(); client.starttls(context=context); client.ehlo()
client.login(primary_id, primary_secret)
code, response = client.mail("attacker@unauthorized.test")
assert code == 553 and b"SMTP_SENDER_IDENTITY_UNAUTHORIZED" in response
assert client.mail("billing@example.com")[0] == 250
assert client.rcpt("suppressed@external.test")[0] == 250
code, response = client.data(message)
assert code == 554 and b"EMAIL_SUPPRESSED_COMPLAINT" in response
assert client.sendmail("billing@example.com", ["customer@external.test"], message) == {}
# Apply the operator's credential state transition without starting a
# second runtime within the SMTP connection's read timeout.
with sqlite3.connect(state_db) as db:
    assert db.execute(
        "UPDATE api_credentials SET revoked_at=? WHERE id=?",
        ("2026-09-01T00:00:00Z", primary_id),
    ).rowcount == 1
try:
    client.sendmail("billing@example.com", ["customer@external.test"], message)
    raise AssertionError("Revocation must end submission authority for an existing session")
except smtplib.SMTPDataError as error:
    assert error.smtp_code == 535
    assert b"SMTP_AUTH_SESSION_INVALID" in error.smtp_error
client.quit()
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
rg -q '"mode": "submission"' "${fixture_dir}/server.json"
rg -q '"accepted_messages": 1' "${fixture_dir}/server.json"
if rg -q "${primary_secret}|${limited_secret}" "${fixture_dir}/server.json" "${fixture_dir}/server.err"; then exit 1; fi

queue_out="$("${repo_dir}/bin/kujo-email" queue status)"
rg -q '"state": "QUEUED"' <<<"${queue_out}"
message_id="$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT message_id FROM smtp_submissions LIMIT 1;')"
trace_out="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
rg -q 'EMAIL_SMTP_SUBMISSION_ACCEPTED' <<<"${trace_out}"
rg -q 'EMAIL_QUEUED_LOCAL_ONLY' <<<"${trace_out}"
raw_file="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT raw_path FROM smtp_submissions WHERE message_id='${message_id}';")"
test -f "${raw_file}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${raw_file}")" = "600"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${fixture_dir}/state/smtp-spool")" = "700"
test "$(find "${fixture_dir}/state/smtp-spool" -type f -name '.kujo-private-spool-*.tmp' | wc -l | tr -d ' ')" = "0"

echo "SMTP submission interoperability and session revocation tests passed"
