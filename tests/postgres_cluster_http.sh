#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_http_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-http.XXXXXX")"
url_file="${fixture_dir}/database.url"
server_a_pid=""
server_b_pid=""
cleanup() {
  for pid in "${server_a_pid}" "${server_b_pid}"; do
    if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
      kill "${pid}" 2>/dev/null || true
      wait "${pid}" 2>/dev/null || true
    fi
  done
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

command -v createdb >/dev/null
command -v dropdb >/dev/null
command -v psql >/dev/null
command -v curl >/dev/null
test -x "${kujo_bin}"
createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=1
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export KUJO_EMAIL_CLUSTER_CONTROL_SETUP=1
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/shared-cas"
export KUJO_EMAIL_ENV=test
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=1700000100

"${kujo_bin}" run "${repo_dir}/tests/cluster_http_setup.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/cluster-setup.json"
python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["schema_version"] == 5' "${fixture_dir}/cluster-setup.json"

export KUJO_EMAIL_STATE_DIR="${fixture_dir}/base-state"
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST "${repo_dir}/bin/kujo-email" init example.com >/dev/null
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST "${repo_dir}/bin/kujo-email" credential create --name cluster-api --scopes email:send:transactional,email:message:read-own,email:queue:read,email:suppression:check,email:suppression:remove --secret-output-file "${fixture_dir}/api.secret" --apply >/dev/null
api_secret="$(<"${fixture_dir}/api.secret")"
credential_id="${api_secret%%.*}"
control_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000001)"
control_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${control_plan}")"
control_receipt="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000001 --plan-hash "${control_hash}" --apply)"
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"]; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1
cp -R "${fixture_dir}/base-state" "${fixture_dir}/node-a"
cp -R "${fixture_dir}/base-state" "${fixture_dir}/node-b"

KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" KUJO_EMAIL_CLUSTER_CONFIG_DIGEST=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb \
  "${repo_dir}/bin/kujo-email" send --from billing@example.com --to mismatch@gmail.com --kind transactional \
  --subject Mismatch --text blocked --idempotency-key config-mismatch >"${fixture_dir}/config-mismatch.json" 2>&1
rg -q 'EMAIL_CLUSTER_LOCAL_CONTROL_DRIFT' "${fixture_dir}/config-mismatch.json"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_submissions')" = "0"

ports="$(python3 - <<'PY'
import socket
ports=[]
for _ in range(2):
    sock=socket.socket(); sock.bind(("127.0.0.1",0)); ports.append(sock.getsockname()[1]); sock.close()
print(*ports)
PY
)"
read -r port_a port_b <<<"${ports}"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" "${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port_a}" >"${fixture_dir}/node-a.log" 2>&1 &
server_a_pid="$!"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port_b}" >"${fixture_dir}/node-b.log" 2>&1 &
server_b_pid="$!"
for tuple in "${server_a_pid}:${port_a}:node-a" "${server_b_pid}:${port_b}:node-b"; do
  IFS=: read -r pid port name <<<"${tuple}"
  for _ in $(seq 1 200); do
    if curl --silent --fail "http://127.0.0.1:${port}/health" >"${fixture_dir}/${name}-health.json" 2>/dev/null; then break; fi
    if ! kill -0 "${pid}" 2>/dev/null; then sed -n '1,160p' "${fixture_dir}/${name}.log"; exit 1; fi
    sleep 0.05
  done
  test -s "${fixture_dir}/${name}-health.json"
done

message='{"kind":"transactional","from":"billing@example.com","to":["one@gmail.com"],"cc":["two@yahoo.com"],"subject":"Cluster receipt","text":"cluster-private-text","html":"<p>cluster-private-html</p>","attachments":[{"filename":"receipt.txt","content_type":"text/plain","content_base64":"Y2x1c3Rlci1wcml2YXRlLWF0dGFjaG1lbnQ="}]}'
psql -d "${db_name}" -Atc 'SELECT pg_advisory_lock(1296387652); SELECT pg_sleep(2); SELECT pg_advisory_unlock(1296387652);' >"${fixture_dir}/content-guard-holder.log" &
guard_pid="$!"
for _ in $(seq 1 100); do
  if test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM pg_locks WHERE locktype='advisory' AND objid=1296387652 AND granted")" -ge 1; then break; fi
  sleep 0.02
done
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM pg_locks WHERE locktype='advisory' AND objid=1296387652 AND granted")" -ge 1
curl_pids=()
for item in "a:${port_a}" "b:${port_b}"; do
  IFS=: read -r name port <<<"${item}"
  curl --silent --retry 3 --retry-all-errors --retry-delay 1 --output "${fixture_dir}/send-${name}.json" --write-out '%{http_code}' \
    -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: shared-order-1' \
    --data "${message}" "http://127.0.0.1:${port}/v1/messages" >"${fixture_dir}/send-${name}.status" &
  curl_pids+=("$!")
done
sleep 0.2
for pid in "${curl_pids[@]}"; do kill -0 "${pid}" 2>/dev/null; done
test "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob' 2>/dev/null | wc -l | tr -d ' ')" = "0"
wait "${guard_pid}"
for pid in "${curl_pids[@]}"; do wait "${pid}"; done
for name in a b; do
  if [[ ! -s "${fixture_dir}/send-${name}.json" ]]; then
    sed -n '1,200p' "${fixture_dir}/node-${name}.log"
    exit 1
  fi
done
python3 - "${fixture_dir}/send-a.status" "${fixture_dir}/send-a.json" "${fixture_dir}/send-b.status" "${fixture_dir}/send-b.json" <<'PY'
import json,sys
statuses=[]; payloads=[]
for status_path,json_path in ((sys.argv[1],sys.argv[2]),(sys.argv[3],sys.argv[4])):
    statuses.append(int(open(status_path).read()))
    payloads.append(json.load(open(json_path)))
assert sorted(statuses) == [200,202], (statuses,payloads)
assert all(v["ok"] and v["data"]["result"]["delivery_mode"] == "cluster" for v in payloads)
assert {v["data"]["result"]["idempotent_replay"] for v in payloads} == {False,True}
assert len({v["data"]["result"]["message_id"] for v in payloads}) == 1
assert len({v["data"]["result"]["payload_ref"] for v in payloads}) == 1
PY
message_id="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["result"]["message_id"])' "${fixture_dir}/send-a.json")"
trace_status="$(curl --silent --output "${fixture_dir}/trace.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" "http://127.0.0.1:${port_b}/v1/messages/${message_id}/trace")"
test "${trace_status}" = "200"
python3 - "${fixture_dir}/trace.json" <<'PY'
import json,sys
v=json.load(open(sys.argv[1]))["data"]["result"]
assert v["ok"] and v["message"]["state"] == "QUEUED"
assert [e["event_type"] for e in v["events"]] == ["email.accepted","email.queued"]
assert v["body_included"] is False and "cluster-private" not in json.dumps(v)
PY
queue_status="$(curl --silent --output "${fixture_dir}/queue.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" "http://127.0.0.1:${port_a}/v1/queue/status")"
test "${queue_status}" = "200"
python3 -c 'import json,sys; v=json.load(open(sys.argv[1]))["data"]["result"]; assert v["ok"] and v["total"] == 2 and v["states"] == [{"count":2,"earliest_next_attempt_at":1700000100,"maximum_attempt":0,"state":"QUEUED"}]' "${fixture_dir}/queue.json"

test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_submissions')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_recipients')" = "2"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_queue')" = "2"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_events')" = "4"
test "$(psql -d "${db_name}" -Atc "SELECT accepted_recipients FROM email_cluster_limit_buckets WHERE subject_key='${credential_id}' AND window_start=1700000100")" = "2"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_limit_decisions')" = "1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_objects WHERE state='ACTIVE'")" = "4"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_references WHERE state='ACTIVE'")" = "4"
test "$(sqlite3 "${fixture_dir}/node-a/email.db" 'SELECT COUNT(*) FROM messages')" = "0"
test "$(sqlite3 "${fixture_dir}/node-b/email.db" 'SELECT COUNT(*) FROM messages')" = "0"

payload_ref="$(psql -d "${db_name}" -Atc 'SELECT payload_ref FROM email_cluster_submissions')"
payload_size="$(psql -d "${db_name}" -Atc 'SELECT payload_size FROM email_cluster_submissions')"
payload_sha="${payload_ref#blob:sha256:}"
"${repo_dir}/bin/kujo-email" blob-store resolve --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --tenant default --ref "${payload_ref}" --size "${payload_size}" --sha256 "${payload_sha}" >"${fixture_dir}/resolved.json"
manifest_path="$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}" -type f -name "${payload_sha}.blob")"
python3 - "${repo_dir}" "${manifest_path}" "${KUJO_EMAIL_CLUSTER_CONFIG_DIGEST}" <<'PY'
import json,sys
import jsonschema
v=json.load(open(sys.argv[2]))
jsonschema.validate(v,json.load(open(sys.argv[1] + "/schemas/cluster-message-manifest.schema.json")))
assert v["schema"] == "dev.kujolang.email.cluster-message-manifest.v1"
assert v["config_version"] == 1 and v["config_digest"] == sys.argv[3]
assert len(v["recipients"]) == 2 and len(v["parts"]) == 3
assert all(p["ref"].startswith("blob:sha256:") for p in v["parts"])
raw=open(sys.argv[2],"rb").read()
assert b"cluster-private-text" not in raw and b"cluster-private-html" not in raw and b"cluster-private-attachment" not in raw
PY
if rg -F "${api_secret}" "${KUJO_EMAIL_SHARED_BLOB_DIR}" "${fixture_dir}"/send-*.json "${fixture_dir}"/node-*.log >/dev/null; then exit 1; fi

conflict_status="$(curl --silent --output "${fixture_dir}/conflict.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: shared-order-1' --data '{"kind":"transactional","from":"billing@example.com","to":["one@gmail.com"],"subject":"Changed","text":"changed"}' "http://127.0.0.1:${port_b}/v1/messages")"
test "${conflict_status}" = "409"
rg -q 'EMAIL_IDEMPOTENCY_CONFLICT' "${fixture_dir}/conflict.json"

KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" "${repo_dir}/bin/kujo-email" suppression add --recipient blocked@example.net --scope recipient --reason complaint >"${fixture_dir}/suppression-add.json"
rg -q 'EMAIL_CLUSTER_SUPPRESSION_ADDED' "${fixture_dir}/suppression-add.json"
check_status="$(curl --silent --output "${fixture_dir}/suppression-check.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' --data '{"recipient":"blocked@example.net"}' "http://127.0.0.1:${port_b}/v1/suppressions/check")"
test "${check_status}" = "200"
rg -q 'EMAIL_SUPPRESSED_COMPLAINT' "${fixture_dir}/suppression-check.json"
suppressed_status="$(curl --silent --output "${fixture_dir}/suppressed.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: blocked-1' --data '{"kind":"transactional","from":"billing@example.com","to":["blocked@example.net"],"subject":"Blocked","text":"must not queue"}' "http://127.0.0.1:${port_a}/v1/messages")"
test "${suppressed_status}" = "409"
rg -q 'EMAIL_SUPPRESSED_COMPLAINT' "${fixture_dir}/suppressed.json"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_queue')" = "2"
remove_status="$(curl --silent --output "${fixture_dir}/suppression-remove.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' --data '{"recipient":"blocked@example.net","audit_reason":"recipient appealed and operator verified consent"}' "http://127.0.0.1:${port_b}/v1/suppressions/remove")"
test "${remove_status}" = "200"
rg -q 'EMAIL_CLUSTER_SUPPRESSION_REMOVED' "${fixture_dir}/suppression-remove.json"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_audit_records')" = "1"
clear_status="$(curl --silent --output "${fixture_dir}/suppression-clear.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' --data '{"recipient":"blocked@example.net"}' "http://127.0.0.1:${port_a}/v1/suppressions/check")"
test "${clear_status}" = "200"
rg -q 'EMAIL_SUPPRESSION_CLEAR' "${fixture_dir}/suppression-clear.json"

scheduled_status="$(curl --silent --output "${fixture_dir}/scheduled.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: scheduled-1' --data '{"kind":"transactional","from":"billing@example.com","to":["later@outlook.com"],"subject":"Later","text":"scheduled","scheduled_epoch":1800000000}' "http://127.0.0.1:${port_b}/v1/messages")"
test "${scheduled_status}" = "202"
test "$(psql -d "${db_name}" -Atc "SELECT next_attempt_at FROM email_cluster_queue WHERE destination_group='microsoft'")" = "1800000000"
limited_status="$(curl --silent --output "${fixture_dir}/limited.json" --write-out '%{http_code}' -H "Authorization: Bearer ${api_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: over-shared-limit' --data '{"kind":"transactional","from":"billing@example.com","to":["r01@example.net","r02@example.net","r03@example.net","r04@example.net","r05@example.net","r06@example.net","r07@example.net","r08@example.net","r09@example.net","r10@example.net","r11@example.net","r12@example.net","r13@example.net","r14@example.net","r15@example.net","r16@example.net","r17@example.net","r18@example.net"],"subject":"Shared limit","text":"must not queue"}' "http://127.0.0.1:${port_a}/v1/messages")"
test "${limited_status}" = "429"
rg -q 'EMAIL_SEND_LIMIT_EXCEEDED' "${fixture_dir}/limited.json"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_queue')" = "3"
test "$(psql -d "${db_name}" -Atc "SELECT accepted_recipients FROM email_cluster_limit_buckets WHERE subject_key='${credential_id}' AND window_start=1700000100")" = "3"

echo "postgres cluster HTTP submission: passed"
