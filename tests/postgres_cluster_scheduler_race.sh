#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_scheduler_race_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-scheduler-race.XXXXXX")"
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
  --transcript "${fixture_dir}/transcript.json" --sessions 8 --accept-timeout-seconds 60 \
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
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"]; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1
for node in node-a node-b; do
  "${repo_dir}/bin/kujo-email" cluster node register --database-url-file "${url_file}" --node "${node}" --config-version 1 --config-digest "${KUJO_EMAIL_CLUSTER_CONFIG_DIGEST}" --now-epoch 101 >/dev/null
done
KUJO_EMAIL_NOW_EPOCH=102 "${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination all --kind all \
  --attempted 10 --accepted 10 --baseline-rate-per-hour 10 --baseline-concurrency 2 --signal-freshness race --apply >/dev/null
KUJO_EMAIL_NOW_EPOCH=103 "${repo_dir}/bin/kujo-email" warmup evaluate --domain example.com --healthy-windows 2 --policy-ceiling 10 --apply >/dev/null
cp -R "${fixture_dir}/base" "${fixture_dir}/node-a"
cp -R "${fixture_dir}/base" "${fixture_dir}/node-b"

for index in $(seq 1 8); do
  KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" "${repo_dir}/bin/kujo-email" send \
    --from sender@example.com --to "receiver-${index}@gmail.com" --kind transactional \
    --subject "Cluster Race ${index}" --text "shared-race-body-${index}" \
    --idempotency-key "cluster-race-${index}" >/dev/null
done

KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" KUJO_EMAIL_CLUSTER_NODE_ID=node-a KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 \
  "${repo_dir}/bin/kujo-email" server scheduler-service --name node-a --route-mode relay --relay cluster-relay \
  --max-messages 4 --max-concurrency 1 --max-restarts 0 --max-idle-polls 200 --poll-interval-ms 10 \
  --lease-seconds 30 --child-timeout-ms 180000 --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem" >"${fixture_dir}/node-a.json" &
pid_a="$!"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" KUJO_EMAIL_CLUSTER_NODE_ID=node-b KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 \
  "${repo_dir}/bin/kujo-email" server scheduler-service --name node-b --route-mode relay --relay cluster-relay \
  --max-messages 4 --max-concurrency 1 --max-restarts 0 --max-idle-polls 200 --poll-interval-ms 10 \
  --lease-seconds 30 --child-timeout-ms 180000 --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem" >"${fixture_dir}/node-b.json" &
pid_b="$!"
wait "${pid_a}"
wait "${pid_b}"
python3 - "${fixture_dir}/node-a.json" "${fixture_dir}/node-b.json" <<'PY'
import json, sys
failed = False
for path in sys.argv[1:]:
    value = json.load(open(path, encoding="utf-8"))
    if not value.get("ok") or value.get("data", {}).get("processed") != 4:
        print(json.dumps({"path": path, "result": value}, sort_keys=True), file=sys.stderr)
        failed = True
raise SystemExit(1 if failed else 0)
PY
wait "${fixture_pid}"
fixture_pid=""

python3 - "${fixture_dir}/node-a.json" "${fixture_dir}/node-b.json" "${fixture_dir}/transcript.json" <<'PY'
import json, sys
for path in sys.argv[1:3]:
    value = json.load(open(path, encoding="utf-8"))
    assert value["ok"] and value["data"]["processed"] == 4
    assert "cluster-password" not in json.dumps(value)
    assert "shared-race-body" not in json.dumps(value)
transcript = json.load(open(sys.argv[3], encoding="utf-8"))
assert len(transcript["sessions"]) == 8
assert all(session["authenticated"] for session in transcript["sessions"])
PY

test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_queue WHERE state='DELIVERED' AND attempt=1")" = "8"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_attempts WHERE outcome='DELIVERED' AND response_code=250")" = "8"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_executions WHERE state='COMPLETED'")" = "8"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(DISTINCT message_id) FROM email_cluster_attempts")" = "8"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(DISTINCT node_id) FROM email_cluster_attempts")" = "2"
test "$(psql -d "${db_name}" -Atc "SELECT string_agg(deliveries::text,',' ORDER BY deliveries) FROM (SELECT COUNT(*) AS deliveries FROM email_cluster_attempts GROUP BY node_id) counts")" = "4,4"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_guard_decisions WHERE allowed")" = "8"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_reputation_signals WHERE source_type='delivery_attempt'")" = "16"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_service_controls WHERE service_id IN ('scheduler:node-a','scheduler:node-b') AND state='RUNNING'")" = "2"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_service_heartbeats WHERE service_id IN ('scheduler:node-a','scheduler:node-b') AND node_id IN ('node-a','node-b')")" = "2"

echo "postgres cluster scheduler race: passed"
