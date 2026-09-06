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
    printf 'inbound DKIM fixture retained at %s\n' "${fixture_dir}" >&2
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
export KUJO_EMAIL_DKIM_FIXTURE_PATH="${fixture_dir}/dkim.json"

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
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 2 \
  --certificate-path "${fixture_dir}/tls-cert.pem" --private-key-path "${fixture_dir}/tls-key.pem" \
  --spf-fixture-file "${repo_dir}/tests/fixtures/inbound-spf.json" \
  --dkim-fixture-file "${fixture_dir}/dkim.json" \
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

def deliver(payload):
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
    assert client.data(payload)[0] == 250
    client.quit()

deliver(message)
deliver(message.replace("DKIM protected inbound body", "DKIM tampered inbound body "))
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dkim.result')='pass';")" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dkim.result')='fail';")" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dkim.signatures[0].code')='DKIM_BODY_HASH_MISMATCH';")" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.dkim.signatures[0].key_bits')=2048;")" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM events WHERE event_type='email.dkim_observed' AND reason_code IN ('SMTP_DKIM_OBSERVED_PASS','SMTP_DKIM_OBSERVED_FAIL');")" = "2"
if sqlite3 "${fixture_dir}/state/email.db" "SELECT authentication_json FROM inbound_messages;" | rg -q 'BEGIN PUBLIC KEY|p='; then exit 1; fi
shown="$("${repo_dir}/bin/kujo-email" inbound show "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT id FROM inbound_messages WHERE json_extract(authentication_json,'$.dkim.result')='pass';")")"
rg -q '"dkim_evaluated": true' <<<"${shown}"
rg -q '"result": "pass"' <<<"${shown}"
denied="$({ KUJO_EMAIL_ALLOW_DNS_FIXTURE=0 "${repo_dir}/bin/kujo-email" server smtp-inbound --host 127.0.0.1 --port 1 --dkim-fixture-file "${fixture_dir}/dkim.json"; } 2>/dev/null || true)"
rg -q 'SMTP_DKIM_FIXTURE_DENIED' <<<"${denied}"

printf 'inbound DKIM verification tests: 11 passed\n'
