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
  if [[ "${status}" -ne 0 ]]; then
    for diagnostic_file in api-load.json smtp-load.json api-server.json api-server.err smtp-server.json smtp-server.err; do
      if [[ -f "${fixture_dir}/${diagnostic_file}" ]]; then
        printf '%s\n' "--- ${diagnostic_file}" >&2
        tail -c 8192 "${fixture_dir}/${diagnostic_file}" >&2 || true
        printf '\n' >&2
      fi
    done
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" = "1" ]]; then
    printf 'Performance fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
  exit "${status}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-05T00:00:00Z"
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1

count="${KUJO_EMAIL_PERFORMANCE_COUNT:-8}"
concurrency="${KUJO_EMAIL_PERFORMANCE_CONCURRENCY:-2}"
if ! [[ "${count}" =~ ^[0-9]+$ ]] || (( count < 8 || count > 256 )); then
  printf 'KUJO_EMAIL_PERFORMANCE_COUNT must be 8..256\n' >&2
  exit 2
fi
if ! [[ "${concurrency}" =~ ^[0-9]+$ ]] || (( concurrency < 1 || concurrency > 32 || concurrency > count )); then
  printf 'KUJO_EMAIL_PERFORMANCE_CONCURRENCY must be 1..32 and no greater than count\n' >&2
  exit 2
fi

port_for_test() {
  python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
}

wait_for_control() {
  local service_id="$1" control_table="$2"
  for _ in $(seq 1 600); do
    if [[ -f "${fixture_dir}/state/email.db" ]] && \
      [[ "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM ${control_table} WHERE service_id='${service_id}' AND state='RUNNING';" 2>/dev/null || true)" = "1" ]]; then
      return 0
    fi
    if ! kill -0 "${server_pid}" 2>/dev/null; then
      return 1
    fi
    sleep 0.025
  done
  return 1
}

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/tls-key.pem" -out "${fixture_dir}/tls-cert.pem" \
  >"${fixture_dir}/openssl-tls.log" 2>&1
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 \
  -out "${fixture_dir}/dkim-key.pem" >"${fixture_dir}/openssl-dkim.log" 2>&1
chmod 600 "${fixture_dir}/tls-key.pem" "${fixture_dir}/dkim-key.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" credential create --name performance-client \
  --scopes email:send:transactional --secret-output-file "${fixture_dir}/credential.secret" \
  --apply >/dev/null
credential="$(<"${fixture_dir}/credential.secret")"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE send_limit_policies SET max_recipients=10000 WHERE tenant_id='default';"

api_port="$(port_for_test)"
KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1 "${repo_dir}/bin/kujo-email" server https-service \
  --host 127.0.0.1 --port "${api_port}" --max-connections 0 \
  --max-concurrency "${concurrency}" --max-connections-per-ip 128 \
  --max-connections-per-minute 10000 \
  --certificate-path "${fixture_dir}/tls-cert.pem" --private-key-path "${fixture_dir}/tls-key.pem" \
  --max-session-seconds 180 --read-timeout-ms 180000 --write-timeout-ms 180000 \
  >"${fixture_dir}/api-server.json" 2>"${fixture_dir}/api-server.err" &
server_pid="$!"
if ! wait_for_control "https:127.0.0.1:${api_port}" https_service_controls; then
  sed -n '1,200p' "${fixture_dir}/api-server.err" >&2
  sed -n '1,200p' "${fixture_dir}/api-server.json" >&2
  exit 1
fi
KUJO_EMAIL_LOAD_TIMEOUT_SECONDS=180 python3 "${repo_dir}/tests/load_client.py" api "${api_port}" "${fixture_dir}/tls-cert.pem" \
  "${count}" "${concurrency}" "${server_pid}" "${fixture_dir}/api-load.json" "${credential}" >/dev/null
"${repo_dir}/bin/kujo-email" server control drain --service-id "https:127.0.0.1:${api_port}" \
  --reason performance-complete --apply >/dev/null
wait "${server_pid}"
server_pid=""

rg -q 'HTTPS_SERVICE_COMPLETE' "${fixture_dir}/api-server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM messages;')" = "${count}"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM queue;')" = "${count}"

queue_count=8
if (( count < queue_count )); then queue_count="${count}"; fi
python3 - "${repo_dir}/bin/kujo-email" "${fixture_dir}/queue-load.json" "${queue_count}" <<'PY'
import json, subprocess, sys, time

binary, output, count = sys.argv[1], sys.argv[2], int(sys.argv[3])
latencies = []
started = time.perf_counter()
for index in range(count):
    worker = f"performance-worker-{index}"
    one = time.perf_counter()
    leased = json.loads(subprocess.check_output([binary, "queue", "lease", "--worker", worker, "--now-epoch", "1", "--lease-seconds", "300"], text=True))
    assert leased["ok"] and leased["data"]["leased"]
    message_id = leased["data"]["lease"]["message_id"]
    applied = json.loads(subprocess.check_output([binary, "queue", "apply-result", "--message-id", message_id, "--worker", worker, "--status-code", "250", "--enhanced-code", "2.0.0", "--now-epoch", "1"], text=True))
    assert applied["ok"] and applied["data"]["decision"]["state"] == "DELIVERED"
    latencies.append((time.perf_counter() - one) * 1000)
duration = time.perf_counter() - started
ordered = sorted(latencies)
def percentile(percent):
    index = max(0, min(len(ordered) - 1, (len(ordered) * percent + 99) // 100 - 1))
    return round(ordered[index], 3)
result = {
    "schema":"dev.kujolang.email.queue-performance.v1",
    "operations":count,
    "duration_ms":round(duration * 1000, 3),
    "operations_per_second":round(count / duration, 3),
    "lease_and_result_latency_ms":{"min":round(min(ordered),3),"p50":percentile(50),"p95":percentile(95),"p99":percentile(99),"max":round(max(ordered),3)},
    "measurement_boundary":"two fresh CLI processes plus durable SQLite lease, attempt, reputation, event and state transitions; eight operations remain below the conservative fixture warmup ceiling"
}
open(output,"w",encoding="utf-8").write(json.dumps(result,sort_keys=True)+"\n")
PY

smtp_port="$(port_for_test)"
KUJO_EMAIL_ENABLE_SMTP_SERVICE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound-service \
  --host 127.0.0.1 --port "${smtp_port}" --smtp-host mail.example.com \
  --max-connections 0 --max-concurrency "${concurrency}" \
  --max-connections-per-ip 128 --max-connections-per-minute 1000 \
  --max-session-seconds 180 --read-timeout-ms 180000 --write-timeout-ms 180000 \
  --spf-fixture-file "${repo_dir}/tests/fixtures/inbound-spf.json" \
  --dmarc-fixture-file "${repo_dir}/tests/fixtures/concurrent-inbound-dmarc.json" \
  --certificate-path "${fixture_dir}/tls-cert.pem" --private-key-path "${fixture_dir}/tls-key.pem" \
  --read-timeout-ms 60000 --write-timeout-ms 60000 \
  >"${fixture_dir}/smtp-server.json" 2>"${fixture_dir}/smtp-server.err" &
server_pid="$!"
if ! wait_for_control "inbound:127.0.0.1:${smtp_port}" smtp_service_controls; then
  exit 1
fi
KUJO_EMAIL_LOAD_TIMEOUT_SECONDS=180 python3 "${repo_dir}/tests/load_client.py" smtp "${smtp_port}" "${fixture_dir}/tls-cert.pem" \
  "${count}" "${concurrency}" "${server_pid}" "${fixture_dir}/smtp-load.json" >/dev/null
"${repo_dir}/bin/kujo-email" server control drain --service-id "inbound:127.0.0.1:${smtp_port}" \
  --reason performance-complete --apply >/dev/null
wait "${server_pid}"
server_pid=""
rg -q 'SMTP_SERVICE_COMPLETE' "${fixture_dir}/smtp-server.json"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM inbound_messages;')" = "${count}"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM inbound_messages WHERE state='RECEIVED' AND json_extract(authentication_json,'$.dmarc.result')='pass';")" = "${count}"

KUJO_EMAIL_PERFORMANCE_PRIVATE_KEY="${fixture_dir}/dkim-key.pem" \
KUJO_EMAIL_PERFORMANCE_OUTPUT="${fixture_dir}/primitives.json" \
  "${KUJO_BIN}" run "${repo_dir}/tests/performance_primitives.kujo" >/dev/null

python3 - "${fixture_dir}" "${repo_dir}/schemas/performance-report.schema.json" "${KUJO_EMAIL_PERFORMANCE_OUTPUT:-}" "${queue_count}" <<'PY'
import json, os, platform, sqlite3, sys
from pathlib import Path
import jsonschema

fixture = Path(sys.argv[1])
schema_path = Path(sys.argv[2])
output_path = sys.argv[3]
queue_count = int(sys.argv[4])
api = json.loads((fixture / "api-load.json").read_text())
smtp = json.loads((fixture / "smtp-load.json").read_text())
queue = json.loads((fixture / "queue-load.json").read_text())
primitives = json.loads((fixture / "primitives.json").read_text())
database = fixture / "state" / "email.db"
connection = sqlite3.connect(database)
counts = dict(connection.execute("SELECT event_type,COUNT(*) FROM events GROUP BY event_type ORDER BY event_type").fetchall())
message_count = connection.execute("SELECT COUNT(*) FROM messages").fetchone()[0]
inbound_count = connection.execute("SELECT COUNT(*) FROM inbound_messages").fetchone()[0]
attempt_count = connection.execute("SELECT COUNT(*) FROM message_attempts").fetchone()[0]
connection.close()
raw_content_bytes = sum(path.stat().st_size for directory in ("blobs","mime","wire","inbound") for path in (fixture / "state" / directory).glob("**/*") if path.is_file())
result = {
    "schema":"dev.kujolang.email.performance-report.v1",
    "profile":"bounded-single-node-loopback",
    "measured_at":"2026-09-05T00:00:00Z",
    "claim_scope":"development evidence only; not a production capacity guarantee",
    "environment":{"system":platform.system(),"release":platform.release(),"machine":platform.machine(),"logical_cpus":os.cpu_count()},
    "api":api,"smtp":smtp,"queue":queue,"primitives":primitives,
    "storage":{"database_bytes":database.stat().st_size,"raw_content_bytes":raw_content_bytes,"message_rows":message_count,"inbound_rows":inbound_count,"attempt_rows":attempt_count,"event_rows":sum(counts.values()),"event_types":counts}
}
assert api["errors"] == 0 and api["completed"] == api["connections"]
assert smtp["errors"] == 0 and smtp["completed"] == smtp["connections"]
assert queue["operations"] == queue_count
assert message_count == api["connections"] and inbound_count == smtp["connections"] and attempt_count == queue_count
jsonschema.validate(result,json.loads(schema_path.read_text()))
payload = json.dumps(result,sort_keys=True)+"\n"
if output_path:
    Path(output_path).write_text(payload,encoding="utf-8")
print(payload,end="")
PY

echo "bounded single-node performance tests: $((count * 3 + 12)) passed" >&2
