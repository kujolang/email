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
    printf 'inbound SPF fixture retained at %s\n' "${fixture_dir}" >&2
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

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
"${repo_dir}/bin/kujo-email" server smtp-inbound \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 3 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --spf-fixture-file "${repo_dir}/tests/fixtures/inbound-spf.json" \
  --read-timeout-ms 15000 --write-timeout-ms 15000 \
  >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}/cert.pem" <<'PY'
import smtplib
import ssl
import sys
import time

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])

def connect(helo):
    client = None
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        try:
            client = smtplib.SMTP("localhost", port, timeout=15)
            break
        except OSError:
            time.sleep(0.05)
    assert client is not None
    code, response = client.ehlo(helo)
    assert code == 250, ("pre-TLS EHLO", code, response)
    code, response = client.starttls(context=context)
    assert code == 220, ("STARTTLS", code, response)
    code, response = client.ehlo(helo)
    assert code == 250, ("post-TLS EHLO", code, response)
    return client

message = (
    "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
    "From: sender@pass.example\r\n"
    "To: user@example.com\r\n"
    "Subject: SPF pass\r\n"
    "\r\n"
    "accepted after peer-bound SPF\r\n"
)
passing = connect("client.example.net")
code, response = passing.mail("sender@pass.example")
assert code == 250 and b"SMTP_SPF_PASS" in response
assert passing.rcpt("user@example.com")[0] == 250
assert passing.data(message)[0] == 250
passing.quit()

failing = connect("client.example.net")
code, response = failing.mail("sender@fail.example")
assert code == 550 and b"SMTP_SPF_FAIL" in response
code, response = failing.rcpt("user@example.com")
assert code == 503 and b"SMTP_RCPT_BAD_SEQUENCE" in response
failing.quit()

null_sender = connect("client.example.net")
code, response = null_sender.mail("")
assert code == 250 and b"SMTP_SPF_PASS" in response
assert null_sender.rcpt("user@example.com")[0] == 250
null_message = "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: postmaster@client.example.net\r\nTo: user@example.com\r\nSubject: DSN\r\n\r\nnull reverse path\r\n"
assert null_sender.data(null_message)[0] == 250
null_sender.quit()
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM inbound_messages;')" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE json_extract(authentication_json,'$.spf.result')='pass' AND json_extract(authentication_json,'$.client_ip')='127.0.0.1';")" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE mail_from='sender@pass.example' AND json_extract(authentication_json,'$.spf.dns_lookups')=1;")" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM events WHERE event_type='email.authentication_observed' AND reason_code='SMTP_SPF_OBSERVED_PASS';")" = "2"

message_id="$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT id FROM inbound_messages ORDER BY id LIMIT 1;')"
shown="$("${repo_dir}/bin/kujo-email" inbound show "${message_id}")"
rg -q '"authentication"' <<<"${shown}"
rg -q '"spf_evaluated": true' <<<"${shown}"
rg -q '"client_ip": "127.0.0.1"' <<<"${shown}"
if rg -q 'accepted after peer-bound SPF|null reverse path' <<<"${shown}"; then exit 1; fi

sqlite3 "${fixture_dir}/state/email.db" "INSERT INTO inbound_messages (id,tenant_id,mail_from,recipients_json,peer_address,message_sha256,message_size,raw_path,mime_json,authentication_json,state,received_at) VALUES ('em_inbound_000000000000000000000000','default','legacy@remote.test','[\"user@example.com\"]','127.0.0.1:25','0000000000000000000000000000000000000000000000000000000000000000',0,'legacy.eml','{}','{\"schema\":\"dev.kujolang.email.inbound-authentication.v1\",\"spf_evaluated\":false,\"identity_domain\":\"\",\"client_ip\":\"\",\"spf\":null,\"dkim_evaluated\":false,\"dkim\":null,\"dkim_reason_code\":\"SMTP_DKIM_LEGACY_NOT_EVALUATED\",\"dmarc_evaluated\":false,\"dmarc\":null,\"dmarc_reason_code\":\"SMTP_DMARC_LEGACY_NOT_EVALUATED\",\"reason_code\":\"SMTP_SPF_LEGACY_NOT_EVALUATED\",\"evidence_ref\":\"evidence:spf:legacy-not-evaluated\"}','RECEIVED','2026-09-01T00:00:00Z');"
legacy_list="$("${repo_dir}/bin/kujo-email" inbound list)"
rg -q 'SMTP_SPF_LEGACY_NOT_EVALUATED' <<<"${legacy_list}"
rg -q 'SMTP_DKIM_LEGACY_NOT_EVALUATED' <<<"${legacy_list}"
rg -q '"dkim_evaluated": false' <<<"${legacy_list}"
rg -q 'SMTP_DMARC_LEGACY_NOT_EVALUATED' <<<"${legacy_list}"
rg -q '"dmarc_evaluated": false' <<<"${legacy_list}"
if rg -q 'authentication_json|recipients_json' <<<"${legacy_list}"; then exit 1; fi

denied="$({ KUJO_EMAIL_ALLOW_DNS_FIXTURE=0 "${repo_dir}/bin/kujo-email" server smtp-inbound --host 127.0.0.1 --port 1 --spf-fixture-file "${repo_dir}/tests/fixtures/inbound-spf.json"; } 2>/dev/null || true)"
rg -q 'SMTP_SPF_FIXTURE_DENIED' <<<"${denied}"

printf 'inbound SPF pre-accept tests: 22 passed\n'
