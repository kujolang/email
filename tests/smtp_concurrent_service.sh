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
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" = "1" ]]; then
    printf 'SMTP concurrent fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-01T00:00:00Z"
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1

port_for_test() {
  python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
}

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
disabled="$(${repo_dir}/bin/kujo-email server smtp-inbound-service --host 127.0.0.1 --port 2525)"
rg -q 'SMTP_SERVICE_DISABLED' <<<"${disabled}"

invalid="$(KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound-service \
  --host 127.0.0.1 --port 2525 --max-connections 0 --max-concurrency 2 --collect-results \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem")"
rg -q 'SMTP_SERVICE_UNBOUNDED_RESULTS_DENIED' <<<"${invalid}"

inbound_port="$(port_for_test)"
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound-service \
  --host 127.0.0.1 --port "${inbound_port}" --smtp-host mail.example.com \
  --max-connections 2 --max-concurrency 2 --collect-results \
  --spf-fixture-file "${repo_dir}/tests/fixtures/inbound-spf.json" \
  --dmarc-fixture-file "${repo_dir}/tests/fixtures/concurrent-inbound-dmarc.json" \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 5000 --write-timeout-ms 5000 \
  >"${fixture_dir}/inbound-server.json" 2>"${fixture_dir}/inbound-server.err" &
server_pid="$!"

python3 - "${inbound_port}" "${fixture_dir}/cert.pem" <<'PY'
import smtplib
import ssl
import sys
import threading
import time
import traceback

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])
barrier = threading.Barrier(2)
errors = []

def deliver(index):
    try:
        client = None
        for _ in range(1200):
            try:
                client = smtplib.SMTP("localhost", port, timeout=5)
                break
            except OSError:
                time.sleep(0.05)
        assert client is not None, "SMTP fixture did not start within the bounded startup window"
        assert client.ehlo(f"client-{index}.example.net")[0] == 250
        assert client.starttls(context=context)[0] == 220
        assert client.ehlo(f"client-{index}.example.net")[0] == 250
        barrier.wait(timeout=15)
        message = (
            "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
            "From: sender@remote.test\r\n"
            "To: user@example.com\r\n"
            "Subject: Concurrent inbound\r\n"
            "MIME-Version: 1.0\r\n"
            "Content-Type: text/plain; charset=UTF-8\r\n"
            "\r\n"
            "bounded concurrent body\r\n"
        )
        assert client.sendmail("sender@remote.test", ["user@example.com"], message) == {}
        client.quit()
    except BaseException as exc:
        errors.append((index, repr(exc), traceback.format_exc()))

threads = [threading.Thread(target=deliver, args=(index,)) for index in (1, 2)]
for thread in threads: thread.start()
for thread in threads: thread.join(timeout=30)
assert not any(thread.is_alive() for thread in threads)
if errors: raise AssertionError(errors)
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_SERVICE_COMPLETE' "${fixture_dir}/inbound-server.json"
rg -q '"handled_connections": 2' "${fixture_dir}/inbound-server.json"
rg -q '"max_concurrency": 2' "${fixture_dir}/inbound-server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM inbound_messages;')" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(DISTINCT message_sha256) FROM inbound_messages;')" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE state='RECEIVED' AND json_extract(authentication_json,'$.dmarc.result')='pass';")" = "2"

limit_port="$(port_for_test)"
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound-service \
  --host 127.0.0.1 --port "${limit_port}" --smtp-host mail.example.com \
  --max-connections 2 --max-concurrency 2 --max-connections-per-ip 1 \
  --max-connections-per-minute 10 --max-session-seconds 30 --collect-results \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 5000 --write-timeout-ms 5000 \
  >"${fixture_dir}/limit-server.json" 2>"${fixture_dir}/limit-server.err" &
server_pid="$!"

python3 - "${limit_port}" <<'PY'
import smtplib
import sys
import time

port = int(sys.argv[1])
first = None
for _ in range(1200):
    try:
        first = smtplib.SMTP("127.0.0.1", port, timeout=5)
        break
    except OSError:
        time.sleep(0.05)
assert first is not None, "SMTP limit fixture did not start within the bounded startup window"
assert first.ehlo("limit-holder.example.net")[0] == 250
try:
    smtplib.SMTP("127.0.0.1", port, timeout=5)
    raise AssertionError("per-IP concurrent connection limit was not enforced")
except smtplib.SMTPConnectError as error:
    assert error.smtp_code == 421
    assert b"SMTP_CONNECTION_CONCURRENCY_LIMIT" in error.smtp_error
first.quit()
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_SERVICE_COMPLETE' "${fixture_dir}/limit-server.json"
rg -q '"rejected_connections": 1' "${fixture_dir}/limit-server.json"
rg -q 'SMTP_CONNECTION_CONCURRENCY_LIMIT' "${fixture_dir}/limit-server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM smtp_connection_leases;')" = "0"

credential_out="$(${repo_dir}/bin/kujo-email credential create --name concurrent-submission \
  --scopes email:send:transactional --secret-output-file "${fixture_dir}/submission.secret" --apply)"
credential_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["credential_id"])' <<<"${credential_out}")"
credential_secret="$(<"${fixture_dir}/submission.secret")"
submission_port="$(port_for_test)"
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-submission-service \
  --host 127.0.0.1 --port "${submission_port}" --smtp-host mail.example.com \
  --max-connections 2 --max-concurrency 2 --collect-results \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 5000 --write-timeout-ms 5000 \
  >"${fixture_dir}/submission-server.json" 2>"${fixture_dir}/submission-server.err" &
server_pid="$!"

python3 - "${submission_port}" "${fixture_dir}/cert.pem" "${credential_id}" "${credential_secret}" <<'PY'
import smtplib
import ssl
import sys
import threading
import time
import traceback

port = int(sys.argv[1]); context = ssl.create_default_context(cafile=sys.argv[2])
credential_id, credential_secret = sys.argv[3:]
barrier = threading.Barrier(2)
errors = []

def submit(index):
    try:
        client = None
        for _ in range(1200):
            try:
                client = smtplib.SMTP("localhost", port, timeout=5)
                break
            except OSError:
                time.sleep(0.05)
        assert client is not None, "SMTP submission fixture did not start within the bounded startup window"
        client.ehlo(); client.starttls(context=context); client.ehlo()
        client.login(credential_id, credential_secret)
        barrier.wait(timeout=15)
        message = (
            "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
            "From: billing@example.com\r\n"
            f"To: customer-{index}@external.test\r\n"
            f"Subject: Concurrent submission {index}\r\n"
            "MIME-Version: 1.0\r\n"
            "Content-Type: text/plain; charset=UTF-8\r\n"
            "Content-Transfer-Encoding: 7bit\r\n"
            "\r\n"
            f"queued concurrently {index}\r\n"
        )
        assert client.sendmail("billing@example.com", [f"customer-{index}@external.test"], message) == {}
        client.quit()
    except BaseException as exc:
        errors.append((index, repr(exc), traceback.format_exc()))

threads = [threading.Thread(target=submit, args=(index,)) for index in (1, 2)]
for thread in threads: thread.start()
for thread in threads: thread.join(timeout=30)
assert not any(thread.is_alive() for thread in threads)
if errors: raise AssertionError(errors)
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_SERVICE_COMPLETE' "${fixture_dir}/submission-server.json"
rg -q '"handled_connections": 2' "${fixture_dir}/submission-server.json"
rg -q '"accepted_messages": 2' "${fixture_dir}/submission-server.json"
if rg -q "${credential_secret}" "${fixture_dir}/submission-server.json" "${fixture_dir}/submission-server.err"; then exit 1; fi
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM smtp_submissions;')" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM queue WHERE state='QUEUED';")" = "2"


deadline_port="$(port_for_test)"
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound-service \
  --host 127.0.0.1 --port "${deadline_port}" --smtp-host mail.example.com \
  --max-connections 1 --max-concurrency 1 --collect-results --max-session-seconds 2 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 15000 --write-timeout-ms 5000 \
  >"${fixture_dir}/deadline-server.json" 2>"${fixture_dir}/deadline-server.err" &
server_pid="$!"

python3 - "${deadline_port}" <<'PYTHON'
import smtplib
import sys
import time

port = int(sys.argv[1])
for _ in range(1200):
    try:
        client = smtplib.SMTP("127.0.0.1", port, timeout=6)
        break
    except ConnectionRefusedError:
        time.sleep(0.05)
else:
    raise AssertionError("SMTP deadline fixture did not start")
try:
    assert client.getreply()[0] == -1, "Session should close at the configured deadline"
except smtplib.SMTPServerDisconnected as error:
    assert "timed out" not in str(error), error
finally:
    client.close()
PYTHON

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_SERVICE_COMPLETE' "${fixture_dir}/deadline-server.json"
rg -q 'SMTP_SESSION_DEADLINE_EXCEEDED' "${fixture_dir}/deadline-server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM smtp_connection_leases;')" = "0"

echo "bounded concurrent SMTP, admission and session deadline tests passed"
