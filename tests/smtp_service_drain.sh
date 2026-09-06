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
export KUJO_EMAIL_NOW="2026-09-02T01:00:00Z"

port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
service_id="inbound:127.0.0.1:${port}"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound-service \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com \
  --max-connections 0 --max-concurrency 2 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 5000 --write-timeout-ms 5000 \
  >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" <<'PY'
import smtplib
import sys
import time
port = int(sys.argv[1])
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        client = smtplib.SMTP("127.0.0.1", port, timeout=5)
        assert client.quit()[0] == 221
        break
    except OSError:
        time.sleep(0.05)
else:
    raise AssertionError("SMTP service did not become ready")
PY

plan_a="$("${repo_dir}/bin/kujo-email" server control drain --service-id "${service_id}" --reason 'rolling upgrade')"
plan_b="$("${repo_dir}/bin/kujo-email" server control drain --service-id "${service_id}" --reason 'rolling upgrade')"
test "${plan_a}" = "${plan_b}"
rg -q 'SMTP_SERVICE_CONTROL_PLANNED' <<<"${plan_a}"
rg -q '"applied": false' <<<"${plan_a}"

applied="$("${repo_dir}/bin/kujo-email" server control drain --service-id "${service_id}" --reason 'rolling upgrade' --apply)"
rg -q 'SMTP_SERVICE_CONTROL_APPLIED' <<<"${applied}"
rg -q '"state": "DRAINING"' <<<"${applied}"

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_SERVICE_COMPLETE' "${fixture_dir}/server.json"
rg -q '"drained": true' "${fixture_dir}/server.json"
rg -q '"drained_workers": 2' "${fixture_dir}/server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM smtp_connection_leases;')" = "0"

blocked="$(KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound-service \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com \
  --max-connections 1 --max-concurrency 1 \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem")"
rg -q 'SMTP_SERVICE_DRAINED' <<<"${blocked}"

resumed="$("${repo_dir}/bin/kujo-email" server control resume --service-id "${service_id}" --reason 'upgrade complete' --apply)"
rg -q '"state": "RUNNING"' <<<"${resumed}"
status="$("${repo_dir}/bin/kujo-email" server control status --service-id "${service_id}")"
rg -q '"state": "RUNNING"' <<<"${status}"

echo "smtp service drain tests: 14 passed"
