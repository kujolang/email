#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_scheduler_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-scheduler.XXXXXX")"
url_file="${fixture_dir}/database.url"
fixture_pid=""
cleanup() {
  if [[ -n "${fixture_pid}" ]] && kill -0 "${fixture_pid}" 2>/dev/null; then kill "${fixture_pid}" 2>/dev/null || true; wait "${fixture_pid}" 2>/dev/null || true; fi
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

for command in createdb dropdb psql openssl python3; do command -v "${command}" >/dev/null; done
createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_ENTRY_PATH="${repo_dir}/src/main.kujo"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=1
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export KUJO_EMAIL_CLUSTER_CONTROL_SETUP=1
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/shared-cas"
export KUJO_EMAIL_ENV=test
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_ALLOW_SCHEDULER_PRIVATE_FIXTURE=1
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=100
export KUJO_EMAIL_WIRE_DATE='Thu, 05 Sep 2026 00:00:00 +0000'

"${kujo_bin}" run "${repo_dir}/tests/cluster_http_setup.kujo" --allow-fs --allow-env --allow-db >/dev/null
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST \
  "${repo_dir}/bin/kujo-email" init example.com >/dev/null

dkim="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim}")"
KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool create --name transactional --ip 127.0.0.1 \
  --domain example.com --kind transactional --criticality normal --priority 1 --apply >/dev/null

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' \
  -addext 'subjectAltName=DNS:localhost' -keyout "${fixture_dir}/key.pem" \
  -out "${fixture_dir}/cert.pem" >"${fixture_dir}/openssl.log" 2>&1
chmod 0600 "${fixture_dir}/key.pem"
printf '%s\n' '{"username":"cluster-worker","password":"cluster-password"}' >"${fixture_dir}/relay.json"
chmod 0600 "${fixture_dir}/relay.json"

python3 "${repo_dir}/tests/smtp_multi_fixture.py" --port-file "${fixture_dir}/port" \
  --cert "${fixture_dir}/cert.pem" --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/transcript.json" --sessions 1 \
  --ready-file "${fixture_dir}/delivery-ready" \
  --auth-username cluster-worker --auth-password cluster-password &
fixture_pid="$!"
for _ in $(seq 1 200); do [[ -s "${fixture_dir}/port" ]] && break; sleep 0.05; done
test -s "${fixture_dir}/port"
port="$(<"${fixture_dir}/port")"
"${repo_dir}/bin/kujo-email" relay add --name cluster-relay --host 127.0.0.1 --port "${port}" \
  --server-name localhost --credential-file "${fixture_dir}/relay.json" --apply >/dev/null

control_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 101)"
control_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${control_plan}")"
control_receipt="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 101 --plan-hash "${control_hash}" --apply)"
KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"], v; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1
export KUJO_EMAIL_CLUSTER_NODE_ID=scheduler-service-node
"${repo_dir}/bin/kujo-email" cluster node register --database-url-file "${url_file}" --node scheduler-service-node --config-version 1 --config-digest "${KUJO_EMAIL_CLUSTER_CONFIG_DIGEST}" --now-epoch 101 >/dev/null

sent="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to receiver@gmail.com \
  --kind transactional --subject Cluster-Scheduler --text shared-body --idempotency-key cluster-scheduler-1)"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${sent}")"
# Start the bounded acceptance window after publishing control and submission.
# The listener's 60-second accept and five-second SMTP deadlines stay unchanged.
touch "${fixture_dir}/delivery-ready"
result="$(KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 \
  "${repo_dir}/bin/kujo-email" server scheduler-service --name cluster --route-mode relay --relay cluster-relay \
  --max-messages 1 --max-concurrency 1 --max-restarts 0 --max-idle-polls 1 --poll-interval-ms 10 \
  --lease-seconds 30 --child-timeout-ms 180000 --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q 'EMAIL_SCHEDULER_SERVICE_COMPLETE' <<<"${result}"
rg -q '"processed": 1' <<<"${result}"
if rg -q 'cluster-password|shared-body' <<<"${result}"; then exit 1; fi
wait "${fixture_pid}"
fixture_pid=""

test "$(psql -d "${db_name}" -Atc "SELECT state || ':' || attempt FROM email_cluster_queue WHERE message_id='${message_id}'")" = "DELIVERED:1"
test "$(psql -d "${db_name}" -Atc "SELECT state FROM email_cluster_recipients WHERE message_id='${message_id}'")" = "DELIVERED"
pool_id="$(psql -d "${db_name}" -Atc "SELECT ip_pool_id FROM email_cluster_recipients WHERE message_id='${message_id}'")"
test -n "${pool_id}"
test "$(psql -d "${db_name}" -Atc "SELECT state FROM email_cluster_executions WHERE message_id='${message_id}'")" = "COMPLETED"
test "$(psql -d "${db_name}" -Atc "SELECT outcome || ':' || response_code FROM email_cluster_attempts WHERE message_id='${message_id}'")" = "DELIVERED:250"
test "$(psql -d "${db_name}" -Atc "SELECT allowed::int || ':' || reason_code FROM email_cluster_guard_decisions WHERE message_id='${message_id}'")" = "1:DELIVERY_GUARD_ALLOWED"
test "$(psql -d "${db_name}" -Atc "SELECT string_agg(signal_type,',' ORDER BY signal_type) FROM email_cluster_reputation_signals WHERE source_type='delivery_attempt' AND source_id IN (SELECT attempt_id FROM email_cluster_attempts WHERE message_id='${message_id}')")" = "accepted,attempted"
test "$(psql -d "${db_name}" -Atc "SELECT state || ':' || generation FROM email_cluster_service_controls WHERE service_id='scheduler:cluster'")" = "RUNNING:1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_service_heartbeats WHERE service_id='scheduler:cluster' AND node_id='scheduler-service-node'")" = "1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_events WHERE message_id='${message_id}'")" = "5"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM messages WHERE id='${message_id}'")" = "DELIVERED"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT ip_pool_id FROM messages WHERE id='${message_id}'")" = "${pool_id}"
test "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["sessions"]))' "${fixture_dir}/transcript.json")" = "1"
trace="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
rg -q 'EMAIL_SMTP_ACCEPTED' <<<"${trace}"
rg -q '"state": "DELIVERED"' <<<"${trace}"
if rg -q 'shared-body|cluster-password' <<<"${trace}"; then exit 1; fi

cluster_status="$("${repo_dir}/bin/kujo-email" cluster status --database-url-file "${url_file}")"
python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"] and v["data"]["dynamic_policy_backend"] == "postgresql" and v["data"]["reputation_snapshots"] == [] and v["data"]["warmup_states"] == []' <<<"${cluster_status}"

printf '%s\n' '{"username":"cluster-worker","password":"changed-password"}' >"${fixture_dir}/relay.json"
chmod 0600 "${fixture_dir}/relay.json"
drift="$(KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 \
  "${repo_dir}/bin/kujo-email" server scheduler-service --name drift --route-mode relay --relay cluster-relay \
  --max-messages 0 --max-concurrency 1 --max-restarts 0 --max-idle-polls 0 --poll-interval-ms 10 \
  --lease-seconds 30 --child-timeout-ms 180000 --fixture-epoch 101 --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q 'EMAIL_CLUSTER_LOCAL_CONTROL_DRIFT' <<<"${drift}"
rg -q '"production_send_blocked": true' <<<"${drift}"

echo "postgres cluster scheduler delivery: passed"
