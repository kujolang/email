#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_service_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-service.XXXXXX")"
url_file="${fixture_dir}/database.url"
cleanup() {
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  if [[ "${KEEP_FIXTURE:-0}" == 1 ]]; then printf 'fixture retained: %s\n' "${fixture_dir}" >&2; return; fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT
trap 'printf "postgres cluster service failed at line %s\n" "${LINENO}" >&2' ERR

for command in createdb dropdb psql python3 sqlite3; do command -v "${command}" >/dev/null; done
test -x "${kujo_bin}"
createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/shared-cas"
export KUJO_EMAIL_ENV=test
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=100

"${kujo_bin}" run "${repo_dir}/tests/cluster_http_setup.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/cluster-init.json"
"${repo_dir}/bin/kujo-email" init example.com >/dev/null
control_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 2 --now-epoch 100)"
control_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${control_plan}")"
control_receipt="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 2 --now-epoch 100 --plan-hash "${control_hash}" --apply)"
config_digest="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"]; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=2
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="${config_digest}"
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1

for node in node-a node-b; do
  "${repo_dir}/bin/kujo-email" cluster node register --database-url-file "${url_file}" --node "${node}" --config-version 2 --config-digest "${config_digest}" --now-epoch 101 >"${fixture_dir}/${node}-register.json"
done
"${repo_dir}/bin/kujo-email" cluster service register --database-url-file "${url_file}" --service-id scheduler:outbound --node node-a --config-version 2 --config-digest "${config_digest}" --now-epoch 102 >"${fixture_dir}/service-register.json"

plan_a="$("${repo_dir}/bin/kujo-email" cluster service control --database-url-file "${url_file}" --service-id scheduler:outbound --state PAUSED --reason maintenance-window --expected-generation 1 --config-version 2 --config-digest "${config_digest}" --actor operator-a --now-epoch 103)"
plan_b="$("${repo_dir}/bin/kujo-email" cluster service control --database-url-file "${url_file}" --service-id scheduler:outbound --state PAUSED --reason maintenance-window --expected-generation 1 --config-version 2 --config-digest "${config_digest}" --actor operator-a --now-epoch 999)"
cmp <(printf '%s\n' "${plan_a}") <(printf '%s\n' "${plan_b}")
plan_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${plan_a}")"
"${repo_dir}/bin/kujo-email" cluster service control --database-url-file "${url_file}" --service-id scheduler:outbound --state PAUSED --reason maintenance-window --expected-generation 1 --config-version 2 --config-digest "${config_digest}" --actor operator-a --now-epoch 103 --plan-hash wrong --apply >"${fixture_dir}/wrong-hash.json"
"${repo_dir}/bin/kujo-email" cluster service control --database-url-file "${url_file}" --service-id scheduler:outbound --state PAUSED --reason maintenance-window --expected-generation 1 --config-version 2 --config-digest "${config_digest}" --actor operator-a --now-epoch 103 --plan-hash "${plan_hash}" --apply >"${fixture_dir}/paused.json"
"${repo_dir}/bin/kujo-email" cluster service register --database-url-file "${url_file}" --service-id scheduler:outbound --node node-b --config-version 2 --config-digest "${config_digest}" --now-epoch 104 >"${fixture_dir}/reregister.json"
"${repo_dir}/bin/kujo-email" cluster service status --database-url-file "${url_file}" --service-id scheduler:outbound --now-epoch 104 >"${fixture_dir}/paused-status.json"
python3 - "${fixture_dir}/wrong-hash.json" "${fixture_dir}/paused.json" "${fixture_dir}/reregister.json" "${fixture_dir}/paused-status.json" <<'PY'
import json,sys
wrong,paused,registered,status=(json.load(open(p)) for p in sys.argv[1:])
assert not wrong["ok"] and wrong["data"]["code"] == "EMAIL_CLUSTER_SERVICE_PLAN_HASH_MISMATCH"
assert paused["ok"] and paused["data"]["state"] == "PAUSED" and paused["data"]["generation"] == 2
assert registered["ok"] and registered["data"]["registration_preserved_control"] and registered["data"]["state"] == "PAUSED"
assert status["ok"] and status["data"]["authority"] == "postgresql" and status["data"]["state"] == "PAUSED"
PY

resume_plan="$("${repo_dir}/bin/kujo-email" cluster service control --database-url-file "${url_file}" --service-id scheduler:outbound --state RUNNING --reason maintenance-complete --expected-generation 2 --config-version 2 --config-digest "${config_digest}" --actor operator-b --now-epoch 105)"
resume_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${resume_plan}")"
"${repo_dir}/bin/kujo-email" cluster service control --database-url-file "${url_file}" --service-id scheduler:outbound --state RUNNING --reason maintenance-complete --expected-generation 2 --config-version 2 --config-digest "${config_digest}" --actor operator-b --now-epoch 105 --plan-hash "${resume_hash}" --apply >/dev/null

for node in node-a node-b; do
  "${repo_dir}/bin/kujo-email" cluster service heartbeat --database-url-file "${url_file}" --service-id scheduler:outbound --node "${node}" --worker worker-1 --state RUNNING --generation 3 --processed 1 --last-code EMAIL_SERVICE_HEALTHY --started-epoch 100 --now-epoch 106 --ttl-seconds 60 >"${fixture_dir}/${node}-heartbeat.json"
done

pids=()
for node in node-a node-b; do
  "${repo_dir}/bin/kujo-email" cluster service reserve --database-url-file "${url_file}" --service-id scheduler:outbound --node "${node}" --worker worker-1 --peer-ip 192.0.2.55 --peer-address 192.0.2.55:25 --limit 1 --rate-limit 60 --now-epoch 107 --lease-seconds 10 >"${fixture_dir}/${node}-reserve.json" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "${pid}"; done
python3 - "${fixture_dir}/node-a-reserve.json" "${fixture_dir}/node-b-reserve.json" "${fixture_dir}/admitted.txt" <<'PY'
import json,sys
values=[json.load(open(p)) for p in sys.argv[1:3]]
assert sum(bool(v["data"].get("admitted")) for v in values) == 1
assert sorted(v["data"]["code"] for v in values) == ["EMAIL_CLUSTER_SERVICE_CONNECTION_ADMITTED","EMAIL_CLUSTER_SERVICE_CONNECTION_LIMIT"]
admitted=next(v for v in values if v["data"].get("admitted"))
open(sys.argv[3],"w").write(admitted["data"]["lease_id"]+"\n")
PY

# A stale lease must recover deterministically. Node-local SQLite poison must be irrelevant.
sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "INSERT OR REPLACE INTO scheduler_service_controls(service_id,state,reason,updated_at) VALUES ('scheduler:outbound','DRAINING','poisoned','poisoned');"
"${repo_dir}/bin/kujo-email" cluster service reserve --database-url-file "${url_file}" --service-id scheduler:outbound --node node-b --worker worker-2 --peer-ip 192.0.2.55 --peer-address 192.0.2.55:25 --limit 1 --rate-limit 60 --now-epoch 118 --lease-seconds 10 >"${fixture_dir}/recovered.json"
"${kujo_bin}" run "${repo_dir}/tests/cluster_service_projection.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/projection-vm.json"
"${kujo_bin}" run "${repo_dir}/tests/cluster_service_projection.kujo" --interpreter --allow-fs --allow-env --allow-db >"${fixture_dir}/projection-interpreter.json"
cmp "${fixture_dir}/projection-vm.json" "${fixture_dir}/projection-interpreter.json"
KUJO_EMAIL_CLUSTER_NODE_ID=node-b KUJO_EMAIL_NOW_EPOCH=118 "${repo_dir}/bin/kujo-email" server control status --service-id scheduler:outbound >"${fixture_dir}/server-status.json"
python3 - "${repo_dir}" "${fixture_dir}/recovered.json" "${fixture_dir}/projection-vm.json" "${fixture_dir}/server-status.json" <<'PY'
import json,jsonschema,sys
repo=sys.argv[1]
recovered,projection,status=(json.load(open(p)) for p in sys.argv[2:])
assert recovered["ok"] and recovered["data"]["admitted"] and recovered["data"]["slot"] == 1
assert projection["ok"] and projection["authority"] == "postgresql" and len(projection["workers"]) == 2
assert status["ok"] and status["data"]["authority"] == "postgresql" and status["data"]["state"] == "RUNNING"
assert "poisoned" not in json.dumps(status)
jsonschema.validate(status["data"],json.load(open(repo+"/schemas/cluster-service-status.schema.json")))
PY

"${repo_dir}/bin/kujo-email" cluster service register --database-url-file "${url_file}" --service-id scheduler:outbound --node node-a --config-version 2 --config-digest aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa --now-epoch 119 >"${fixture_dir}/drift.json"
python3 - "${fixture_dir}/drift.json" <<'PY'
import json,sys
value=json.load(open(sys.argv[1]))
assert not value["ok"] and value["data"]["code"] == "EMAIL_CLUSTER_CONTROL_NOT_ACTIVE"
PY

test "$(psql -d "${db_name}" -Atc "SELECT state FROM email_cluster_service_controls WHERE service_id='scheduler:outbound'")" = RUNNING
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_service_heartbeats WHERE service_id='scheduler:outbound'")" = 2
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_service_connection_leases WHERE service_id='scheduler:outbound'")" = 1
echo "postgres cluster service control, health, and admission authority: passed"
