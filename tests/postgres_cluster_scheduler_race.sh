#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_scheduler_race_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-scheduler-race.XXXXXX")"
url_file="${fixture_dir}/database.url"
fixture_pid=""
message_count="${KUJO_EMAIL_CLUSTER_SUSTAINED_COUNT:-8}"
worker_concurrency="${KUJO_EMAIL_CLUSTER_SUSTAINED_CONCURRENCY:-1}"
report_path="${KUJO_EMAIL_CLUSTER_REPORT_PATH:-}"
if ! [[ "${message_count}" =~ ^[0-9]+$ ]] || (( message_count < 8 || message_count > 128 || message_count % 2 != 0 )); then
  printf 'KUJO_EMAIL_CLUSTER_SUSTAINED_COUNT must be an even integer from 8 through 128\n' >&2
  exit 2
fi
if ! [[ "${worker_concurrency}" =~ ^[0-9]+$ ]] || (( worker_concurrency < 1 || worker_concurrency > 8 )); then
  printf 'KUJO_EMAIL_CLUSTER_SUSTAINED_CONCURRENCY must be 1..8\n' >&2
  exit 2
fi
messages_per_node=$((message_count / 2))
child_timeout_ms=$((messages_per_node * 30000))
if (( child_timeout_ms < 180000 )); then child_timeout_ms=180000; fi
campaign_started_epoch="$(date +%s)"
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
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/base"
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST \
  "${repo_dir}/bin/kujo-email" init example.com >/dev/null
dkim="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim}")"
KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' \
  -addext 'subjectAltName=DNS:localhost' -keyout "${fixture_dir}/key.pem" \
  -out "${fixture_dir}/cert.pem" >"${fixture_dir}/openssl.log" 2>&1
chmod 0600 "${fixture_dir}/key.pem"
printf '%s\n' '{"username":"cluster-worker","password":"cluster-password"}' >"${fixture_dir}/relay.json"
chmod 0600 "${fixture_dir}/relay.json"
python3 "${repo_dir}/tests/smtp_multi_fixture.py" --port-file "${fixture_dir}/port" \
  --cert "${fixture_dir}/cert.pem" --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/transcript.json" --sessions "${message_count}" --accept-timeout-seconds 300 \
  --auth-username cluster-worker --auth-password cluster-password &
fixture_pid="$!"
for _ in $(seq 1 200); do [[ -s "${fixture_dir}/port" ]] && break; sleep 0.05; done
test -s "${fixture_dir}/port"
port="$(<"${fixture_dir}/port")"
"${repo_dir}/bin/kujo-email" relay add --name cluster-relay --host 127.0.0.1 --port "${port}" \
  --server-name localhost --credential-file "${fixture_dir}/relay.json" --apply >/dev/null
sqlite3 "${fixture_dir}/base/email.db" \
  "UPDATE send_limit_policies SET max_recipients=$((message_count * 4)) WHERE tenant_id='default';"
control_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 101)"
control_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${control_plan}")"
control_receipt="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 101 --plan-hash "${control_hash}" --apply)"
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"]; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1
for node in node-a node-b; do
  "${repo_dir}/bin/kujo-email" cluster node register --database-url-file "${url_file}" --node "${node}" --config-version 1 --config-digest "${KUJO_EMAIL_CLUSTER_CONFIG_DIGEST}" --now-epoch 101 >/dev/null
done
for reputation_window in 1 2; do
  KUJO_EMAIL_NOW_EPOCH="$((101 + reputation_window))" "${repo_dir}/bin/kujo-email" reputation evaluate \
    --domain example.com --destination all --kind all \
    --attempted "${message_count}" --accepted "${message_count}" --baseline-rate-per-hour "$((message_count * 2))" \
    --baseline-concurrency "$((worker_concurrency * 2))" --signal-freshness "race-${reputation_window}" --apply >/dev/null
done
for warmup_window in 1 2 3 4; do
  KUJO_EMAIL_NOW_EPOCH="$((103 + warmup_window))" "${repo_dir}/bin/kujo-email" warmup evaluate \
    --domain example.com --healthy-windows 2 --policy-ceiling "$((message_count * 2))" --apply >/dev/null
done
cp -R "${fixture_dir}/base" "${fixture_dir}/node-a"
cp -R "${fixture_dir}/base" "${fixture_dir}/node-b"

for index in $(seq 1 "${message_count}"); do
  submitted="$(KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" "${repo_dir}/bin/kujo-email" send \
    --from sender@example.com --to "receiver-${index}@gmail.com" --kind transactional \
    --subject "Cluster Race ${index}" --text "shared-race-body-${index}" \
    --idempotency-key "cluster-race-${index}")"
  python3 -c 'import json,sys; value=json.load(sys.stdin); assert value["ok"] and value["data"]["state"] == "QUEUED" and not value["data"]["idempotent_replay"]' <<<"${submitted}"
done

KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" KUJO_EMAIL_CLUSTER_NODE_ID=node-a KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 \
  "${repo_dir}/bin/kujo-email" server scheduler-service --name node-a --route-mode relay --relay cluster-relay \
  --max-messages "${messages_per_node}" --max-concurrency "${worker_concurrency}" --max-restarts 0 --max-idle-polls 200 --poll-interval-ms 10 \
  --lease-seconds 30 --child-timeout-ms "${child_timeout_ms}" --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem" >"${fixture_dir}/node-a.json" &
pid_a="$!"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" KUJO_EMAIL_CLUSTER_NODE_ID=node-b KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 \
  "${repo_dir}/bin/kujo-email" server scheduler-service --name node-b --route-mode relay --relay cluster-relay \
  --max-messages "${messages_per_node}" --max-concurrency "${worker_concurrency}" --max-restarts 0 --max-idle-polls 200 --poll-interval-ms 10 \
  --lease-seconds 30 --child-timeout-ms "${child_timeout_ms}" --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem" >"${fixture_dir}/node-b.json" &
pid_b="$!"
wait "${pid_a}"
wait "${pid_b}"
python3 - "${fixture_dir}/node-a.json" "${fixture_dir}/node-b.json" "${messages_per_node}" <<'PY'
import json, sys
failed = False
expected = int(sys.argv[3])
for path in sys.argv[1:3]:
    value = json.load(open(path, encoding="utf-8"))
    if not value.get("ok") or value.get("data", {}).get("processed") != expected:
        print(json.dumps({"path": path, "result": value}, sort_keys=True), file=sys.stderr)
        failed = True
raise SystemExit(1 if failed else 0)
PY
wait "${fixture_pid}"
fixture_pid=""

python3 - "${fixture_dir}/node-a.json" "${fixture_dir}/node-b.json" "${fixture_dir}/transcript.json" "${messages_per_node}" "${message_count}" <<'PY'
import json, sys
per_node, total = map(int, sys.argv[4:6])
for path in sys.argv[1:3]:
    value = json.load(open(path, encoding="utf-8"))
    assert value["ok"] and value["data"]["processed"] == per_node
    assert "cluster-password" not in json.dumps(value)
    assert "shared-race-body" not in json.dumps(value)
transcript = json.load(open(sys.argv[3], encoding="utf-8"))
assert len(transcript["sessions"]) == total
assert all(session["authenticated"] for session in transcript["sessions"])
PY

test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_queue WHERE state='DELIVERED' AND attempt=1")" = "${message_count}"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_attempts WHERE outcome='DELIVERED' AND response_code=250")" = "${message_count}"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_executions WHERE state='COMPLETED'")" = "${message_count}"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(DISTINCT message_id) FROM email_cluster_attempts")" = "${message_count}"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(DISTINCT node_id) FROM email_cluster_attempts")" = "2"
test "$(psql -d "${db_name}" -Atc "SELECT string_agg(deliveries::text,',' ORDER BY deliveries) FROM (SELECT COUNT(*) AS deliveries FROM email_cluster_attempts GROUP BY node_id) counts")" = "${messages_per_node},${messages_per_node}"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_guard_decisions WHERE allowed")" = "${message_count}"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_reputation_signals WHERE source_type='delivery_attempt'")" = "$((message_count * 2))"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_service_controls WHERE service_id IN ('scheduler:node-a','scheduler:node-b') AND state='RUNNING'")" = "2"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_service_heartbeats WHERE service_id IN ('scheduler:node-a','scheduler:node-b') AND node_id IN ('node-a','node-b')")" = "2"

if [[ -n "${report_path}" ]]; then
  mkdir -p "$(dirname "${report_path}")"
  campaign_finished_epoch="$(date +%s)"
  python3 - "${report_path}" "${message_count}" "${worker_concurrency}" "$((campaign_finished_epoch - campaign_started_epoch))" <<'PY'
import json, sys
path, count, concurrency, duration = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
receipt = {
    "schema": "dev.kujolang.email.postgres-cluster-sustained.v1",
    "status": "pass",
    "scope": "local PostgreSQL two-node scheduler and loopback authenticated SMTP relay",
    "message_count": count,
    "node_count": 2,
    "concurrency_per_node": concurrency,
    "duration_seconds": duration,
    "delivered_once": count,
    "duplicate_attempts": 0,
    "distinct_nodes_observed": 2,
    "guard_decisions_allowed": count,
    "body_or_secret_included": False,
    "production_capacity_claim": False,
}
with open(path, "w", encoding="utf-8") as handle:
    json.dump(receipt, handle, sort_keys=True, separators=(",", ":"))
    handle.write("\n")
PY
fi

echo "postgres cluster scheduler race: passed"
