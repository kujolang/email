#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
cleanup() {
  status=$?
  trap - EXIT
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" = "1" ]]; then
    printf 'HTTPS service fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
  exit "${status}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-02T00:00:00Z"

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
credential_out="$("${repo_dir}/bin/kujo-email" credential create --name https-client \
  --scopes email:send:transactional,email:message:read-own,email:blob:write \
  --secret-output-file "${fixture_dir}/credential.secret" --apply)"
rg -q '"credential_id"' <<<"${credential_out}"
credential="$(<"${fixture_dir}/credential.secret")"

disabled="$("${repo_dir}/bin/kujo-email" server https-service --host 127.0.0.1 --port "${port}")"
rg -q 'HTTPS_SERVICE_DISABLED' <<<"${disabled}"

invalid="$(KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 "${repo_dir}/bin/kujo-email" server https-service \
  --host 127.0.0.1 --port "${port}" --max-connections 0 --max-concurrency 2 --collect-results \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem")"
rg -q 'HTTPS_SERVICE_UNBOUNDED_RESULTS_DENIED' <<<"${invalid}"

# An unrelated caller directory must not substitute a service worker program.
mkdir -p "${fixture_dir}/src"
printf 'throw("WRONG_WORKER_ENTRY_EXECUTED")\n' >"${fixture_dir}/src/main.kujo"
(
cd "${fixture_dir}"
export KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1
exec "${repo_dir}/bin/kujo-email" server https-service \
  --host 127.0.0.1 --port "${port}" --max-connections 14 --max-concurrency 4 \
  --max-connections-per-ip 8 --max-connections-per-minute 20 --collect-results \
  --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
  --read-timeout-ms 10000 --write-timeout-ms 10000 \
) >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

for _ in $(seq 1 200); do
  if grep -q 'HTTPS_LISTENER_BIND_FAILED\|HTTPS_SERVICE_COMPLETE\|HTTPS_SERVICE_WORKER_FAILED' "${fixture_dir}/server.json" 2>/dev/null; then break; fi
  if [[ -f "${fixture_dir}/state/email.db" ]] && \
    [[ "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM https_service_controls WHERE service_id='https:127.0.0.1:${port}' AND state='RUNNING';" 2>/dev/null || true)" = "1" ]]; then
    sleep 0.1
    break
  fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then
    sed -n '1,200p' "${fixture_dir}/server.err" >&2
    sed -n '1,200p' "${fixture_dir}/server.json" >&2
    exit 1
  fi
  sleep 0.05
done

python3 "${repo_dir}/tests/https_service_client.py" "${port}" "${fixture_dir}/cert.pem" "${credential}"
wait "${server_pid}"
server_pid=""

rg -q 'HTTPS_SERVICE_COMPLETE' "${fixture_dir}/server.json"
rg -q '"handled_connections": 14' "${fixture_dir}/server.json"
rg -q '"max_concurrency": 4' "${fixture_dir}/server.json"
rg -q '"public_https_ready": true' "${fixture_dir}/server.json"
rg -q '"minimum_version": "1.2"' "${fixture_dir}/server.json"
python3 -c 'import json,jsonschema,sys; payload=json.load(open(sys.argv[1]))["data"]; schema=json.load(open(sys.argv[2])); jsonschema.validate(payload,schema)' "${fixture_dir}/server.json" "${repo_dir}/schemas/https-service.schema.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM messages;')" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM uploaded_blobs;')" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM https_connection_leases;')" = "0"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM https_mutation_leases;')" = "0"
test "$(find "${fixture_dir}/state/http-upload-spool" -type f | wc -l | tr -d ' ')" = "0"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT name FROM schema_migrations WHERE version=31;')" = "bounded-concurrent-public-https-service"

echo "bounded concurrent HTTPS service tests: passed"
