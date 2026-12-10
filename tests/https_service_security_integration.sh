#!/usr/bin/env bash
set -Eeuo pipefail

# Keep the exact failing assertion visible in Eval's captured stderr. Do not
# print command expansions: fixture paths and generated credentials stay local.
trap 'printf "HTTPS security assertion failed at line %s (exit %s)\n" "$LINENO" "$?" >&2' ERR

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
client_pid=""
cleanup() {
  status=$?
  trap - EXIT
  if [[ -n "${client_pid}" ]] && kill -0 "${client_pid}" 2>/dev/null; then
    kill "${client_pid}" 2>/dev/null || true
    wait "${client_pid}" 2>/dev/null || true
  fi
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" = "1" ]]; then
    printf 'HTTPS security fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
  exit "${status}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-02T00:00:00Z"

new_port() {
  python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
}

make_certificate() {
  local name="$1"
  openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
    -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
    -keyout "${fixture_dir}/${name}.key.pem" -out "${fixture_dir}/${name}.cert.pem" \
    >"${fixture_dir}/${name}.openssl.log" 2>&1
  chmod 600 "${fixture_dir}/${name}.key.pem"
}

wait_for_service() {
  python3 - "${server_pid}" "${port}" "${KUJO_EMAIL_STATE_DIR}/email.db" <<'PY'
import os
import sqlite3
import subprocess
import sys
import time

pid, port, database = sys.argv[1:]
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        os.kill(int(pid), 0)
    except ProcessLookupError:
        raise SystemExit("HTTPS fixture exited before listener readiness")
    listening = subprocess.run(
        ["lsof", "-nP", "-a", "-p", pid, f"-iTCP:{port}", "-sTCP:LISTEN"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2,
    ).returncode == 0
    if listening:
        with sqlite3.connect(database, timeout=1) as connection:
            running = connection.execute(
                "SELECT COUNT(*) FROM https_service_controls WHERE service_id=? AND state='RUNNING'",
                (f"https:127.0.0.1:{port}",),
            ).fetchone()[0]
        if running == 1:
            break
    time.sleep(0.05)
else:
    raise SystemExit("HTTPS fixture listener startup exceeded 60 seconds")
PY
}

start_service() {
  local name="$1"
  local max_connections="$2"
  local max_concurrency="$3"
  shift 3
  port="$(new_port)"
  service_id="https:127.0.0.1:${port}"
  KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 "${repo_dir}/bin/kujo-email" server https-service \
    --host 127.0.0.1 --port "${port}" --max-connections "${max_connections}" \
    --max-concurrency "${max_concurrency}" --collect-results \
    --certificate-path "${active_certificate}" --private-key-path "${active_key}" \
    "$@" >"${fixture_dir}/${name}.json" 2>"${fixture_dir}/${name}.err" &
  server_pid="$!"
  wait_for_service
}

finish_service() {
  local name="$1"
  wait "${server_pid}"
  server_pid=""
  rg -q 'HTTPS_SERVICE_COMPLETE' "${fixture_dir}/${name}.json"
  test ! -s "${fixture_dir}/${name}.err"
}

make_certificate first
make_certificate second
active_certificate="${fixture_dir}/active.cert.pem"
active_key="${fixture_dir}/active.key.pem"
cp "${fixture_dir}/first.cert.pem" "${active_certificate}"
cp "${fixture_dir}/first.key.pem" "${active_key}"
chmod 600 "${active_key}"
cat "${fixture_dir}/first.cert.pem" "${fixture_dir}/second.cert.pem" >"${fixture_dir}/ca-bundle.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null

start_service parser 8 2 --max-connections-per-ip 8 --max-connections-per-minute 20
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" parser
finish_service parser

start_service preflight 1 1
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" preflight
finish_service preflight
test "$(find "${KUJO_EMAIL_STATE_DIR}/http-upload-spool" -type f | wc -l | tr -d ' ')" = "0"

start_service concurrency 2 2 --max-connections-per-ip 1 --max-connections-per-minute 20
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" concurrency "${KUJO_EMAIL_STATE_DIR}/email.db"
finish_service concurrency
rg -q 'HTTPS_CONNECTION_CONCURRENCY_LIMIT' <(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT reason_code FROM https_connection_events WHERE service_id='${service_id}';")

start_service rate 2 1 --max-connections-per-ip 8 --max-connections-per-minute 1
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" rate
finish_service rate
rg -q 'HTTPS_CONNECTION_RATE_LIMIT' <(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT reason_code FROM https_connection_events WHERE service_id='${service_id}';")

start_service slow 1 1 --read-timeout-ms 200 --write-timeout-ms 10000
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" slow
finish_service slow
rg -q 'HTTPS_REQUEST_READ_TIMED_OUT' "${fixture_dir}/slow.json"

start_service session-deadline 1 1 --max-session-seconds 1 --read-timeout-ms 2000 --write-timeout-ms 100
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" session-deadline
finish_service session-deadline
rg -q 'HTTPS_SESSION_DEADLINE_EXCEEDED' "${fixture_dir}/session-deadline.json"

cp "${fixture_dir}/first.cert.pem" "${active_certificate}"
cp "${fixture_dir}/first.key.pem" "${active_key}"
start_service certificate-reload 3 1
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/ca-bundle.pem" certificate-reload \
  "${active_certificate}" "${active_key}" "${fixture_dir}/second.cert.pem" \
  "${fixture_dir}/second.key.pem" "${fixture_dir}/first.key.pem" "${fixture_dir}/ca-bundle.pem"
finish_service certificate-reload
rg -q 'HTTPS_TLS_CERTIFICATE_RELOAD_FAILED' "${fixture_dir}/certificate-reload.json"

cp "${fixture_dir}/first.cert.pem" "${active_certificate}"
cp "${fixture_dir}/first.key.pem" "${active_key}"
start_service legacy-tls 2 1
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" legacy-tls
finish_service legacy-tls
rg -q 'HTTPS_TLS_HANDSHAKE_FAILED' "${fixture_dir}/legacy-tls.json"

# Reuse the closed legacy-TLS listener's port deliberately: its RUNNING control
# row must not be mistaken for readiness of this replacement process.
service_id="https:127.0.0.1:${port}"
KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 "${repo_dir}/bin/kujo-email" server https-service \
  --host 127.0.0.1 --port "${port}" --max-connections 0 --max-concurrency 2 \
  --certificate-path "${active_certificate}" --private-key-path "${active_key}" \
  >"${fixture_dir}/drain.json" 2>"${fixture_dir}/drain.err" &
server_pid="$!"
wait_for_service
drain_result="$("${repo_dir}/bin/kujo-email" server control drain --service-id "${service_id}" --reason maintenance --apply)"
rg -q 'HTTPS_SERVICE_CONTROL_APPLIED' <<<"${drain_result}"
wait "${server_pid}"
server_pid=""
rg -q '"drained": true' "${fixture_dir}/drain.json"
test ! -s "${fixture_dir}/drain.err"
resume_plan_one="$("${repo_dir}/bin/kujo-email" server control resume --service-id "${service_id}" --reason verified)"
resume_plan_two="$("${repo_dir}/bin/kujo-email" server control resume --service-id "${service_id}" --reason verified)"
test "${resume_plan_one}" = "${resume_plan_two}"
rg -q 'HTTPS_SERVICE_CONTROL_PLANNED' <<<"${resume_plan_one}"
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin)["data"]["plan"]; schema=json.load(open(sys.argv[1])); jsonschema.validate(payload,schema)' "${repo_dir}/schemas/https-service-control.schema.json" <<<"${resume_plan_one}"
resume_result="$("${repo_dir}/bin/kujo-email" server control resume --service-id "${service_id}" --reason verified --apply)"
rg -q 'HTTPS_SERVICE_CONTROL_APPLIED' <<<"${resume_result}"
KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 "${repo_dir}/bin/kujo-email" server https-service \
  --host 127.0.0.1 --port "${port}" --max-connections 1 --max-concurrency 1 --collect-results \
  --certificate-path "${active_certificate}" --private-key-path "${active_key}" \
  >"${fixture_dir}/resume.json" 2>"${fixture_dir}/resume.err" &
server_pid="$!"
wait_for_service
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" health
finish_service resume

# A process kill leaves the bounded lease as crash evidence. The next service
# removes it only after its explicit expiry and can then admit a healthy client.
port="$(new_port)"
service_id="https:127.0.0.1:${port}"
KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 "${repo_dir}/bin/kujo-email" server https-service \
  --host 127.0.0.1 --port "${port}" --max-connections 0 --max-concurrency 1 \
  --max-session-seconds 5 --write-timeout-ms 100 --certificate-path "${active_certificate}" \
  --private-key-path "${active_key}" >"${fixture_dir}/lease-kill.json" \
  2>"${fixture_dir}/lease-kill.err" &
server_pid="$!"
wait_for_service
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" hold "${fixture_dir}/hold.ready" \
  >"${fixture_dir}/hold.out" 2>"${fixture_dir}/hold.err" &
client_pid="$!"
for _ in $(seq 1 200); do
  if [[ -f "${fixture_dir}/hold.ready" ]] && [[ "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM https_connection_leases WHERE service_id='${service_id}';")" = "1" ]]; then break; fi
  sleep 0.05
done
test -f "${fixture_dir}/hold.ready"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM https_connection_leases WHERE service_id='${service_id}';")" = "1"
kill -9 "${server_pid}"
kill "${client_pid}" 2>/dev/null || true
set +e
{ wait "${server_pid}"; } 2>/dev/null
{ wait "${client_pid}"; } 2>/dev/null
set -e
server_pid=""
client_pid=""
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM https_connection_leases WHERE service_id='${service_id}';")" = "1"
# Wait for the recorded lease expiry, including the socket-close grace.
expires_at="$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT expires_at FROM https_connection_leases WHERE service_id='${service_id}';")"
now_epoch="$(date +%s)"
test "${expires_at}" -gt 0
test "${expires_at}" -le "$((now_epoch + 8))"
while [[ "$(date +%s)" -lt "${expires_at}" ]]; do sleep 0.1; done
KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 "${repo_dir}/bin/kujo-email" server https-service \
  --host 127.0.0.1 --port "${port}" --max-connections 1 --max-concurrency 1 --collect-results \
  --max-session-seconds 5 --write-timeout-ms 100 --certificate-path "${active_certificate}" \
  --private-key-path "${active_key}" >"${fixture_dir}/lease-recover.json" \
  2>"${fixture_dir}/lease-recover.err" &
server_pid="$!"
wait_for_service
python3 "${repo_dir}/tests/https_service_security_client.py" "${port}" "${fixture_dir}/first.cert.pem" health
finish_service lease-recover

test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM https_connection_leases;')" = "0"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM https_mutation_leases;')" = "0"
echo "bounded HTTPS security integration tests: passed"
