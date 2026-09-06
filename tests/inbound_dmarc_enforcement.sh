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
    printf 'inbound DMARC fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-02T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1
export KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY="${fixture_dir}/private.pem"
export KUJO_EMAIL_DKIM_TEST_PUBLIC_KEY="${fixture_dir}/public.pem"
export KUJO_EMAIL_DKIM_MESSAGE_PATH="${fixture_dir}/message.eml"
export KUJO_EMAIL_DKIM_FIXTURE_PATH="${fixture_dir}/dns.json"

openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "${KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY}" >"${fixture_dir}/openssl.log" 2>&1
openssl pkey -in "${KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY}" -pubout -out "${KUJO_EMAIL_DKIM_TEST_PUBLIC_KEY}" >>"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY}"
"${KUJO_BIN}" run "${repo_dir}/tests/dkim_inbound_fixture.kujo" >/dev/null

port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/tls-key.pem" -out "${fixture_dir}/tls-cert.pem" >>"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/tls-key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" server smtp-inbound \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 4 \
  --certificate-path "${fixture_dir}/tls-cert.pem" --private-key-path "${fixture_dir}/tls-key.pem" \
  --spf-fixture-file "${repo_dir}/tests/fixtures/inbound-spf.json" \
  --dkim-fixture-file "${fixture_dir}/dns.json" \
  --dmarc-fixture-file "${fixture_dir}/dns.json" \
  --now-epoch 1788307200 \
  --read-timeout-ms 5000 --write-timeout-ms 5000 \
  >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}/tls-cert.pem" "${fixture_dir}/message.eml" <<'PY'
import pathlib
import smtplib
import ssl
import sys
import time

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])
message = pathlib.Path(sys.argv[3]).read_text(encoding="ascii")

def deliver(payload, expected):
    client = None
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        try:
            client = smtplib.SMTP("localhost", port, timeout=5)
            break
        except OSError:
            time.sleep(0.05)
    assert client is not None
    assert client.ehlo("client.example.net")[0] == 250
    assert client.starttls(context=context)[0] == 220
    assert client.ehlo("client.example.net")[0] == 250
    assert client.mail("sender@pass.example")[0] == 250
    assert client.rcpt("user@example.com")[0] == 250
    code, _ = client.data(payload)
    assert code == expected, (code, expected)
    client.quit()

deliver(message, 250)
deliver(message.replace("DKIM protected inbound body", "DKIM tampered inbound body "), 550)
deliver(message.replace("sender@example.com", "sender@quarantine.example.com"), 250)
deliver(message.replace("sender@example.com", "sender@temp.example.com"), 451)
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
db="${fixture_dir}/state/email.db"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dmarc.result')='pass' AND state='RECEIVED';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dmarc.result')='fail' AND state='REJECTED';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dmarc.disposition')='quarantine' AND state='QUARANTINED';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dmarc.result')='temperror' AND state='DEFERRED';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM inbound_messages WHERE state IN ('REJECTED','DEFERRED') AND raw_path='';")" = "2"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM events WHERE event_type='email.dmarc_observed';")" = "4"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM events WHERE event_type='email.quarantined' AND reason_code='SMTP_DMARC_POLICY_QUARANTINE';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM events WHERE event_type='email.rejected' AND reason_code='SMTP_DMARC_POLICY_REJECT';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM events WHERE event_type='email.deferred' AND reason_code='SMTP_DMARC_TEMPERROR';")" = "1"
test "$(find "${fixture_dir}/state/smtp-spool" -type f -name '*.eml' | wc -l | tr -d ' ')" = "2"
if sqlite3 "${db}" "SELECT authentication_json FROM inbound_messages;" | rg -q 'v=DMARC1|BEGIN PUBLIC KEY|p='; then exit 1; fi
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM schema_migrations WHERE version=26 AND name='rfc9989-inbound-dmarc-enforcement';")" = "1"

denied="$({ KUJO_EMAIL_ALLOW_DNS_FIXTURE=0 "${repo_dir}/bin/kujo-email" server smtp-inbound --host 127.0.0.1 --port 1 --dmarc-fixture-file "${fixture_dir}/dns.json"; } 2>/dev/null || true)"
rg -q 'SMTP_DMARC_FIXTURE_DENIED' <<<"${denied}"

printf 'inbound DMARC enforcement tests: 13 passed\n'
