#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
fixture_pid=""
cleanup() {
  if [[ -n "${fixture_pid}" ]] && kill -0 "${fixture_pid}" 2>/dev/null; then
    kill "${fixture_pid}" 2>/dev/null || true
  fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_WIRE_DATE="Mon, 31 Aug 2026 00:00:00 +0000"
export KUJO_EMAIL_ALLOW_FIXTURE_DELIVERY=1
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/port" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/transcript.json" &
fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/port"
fixture_port="$(<"${fixture_dir}/port")"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
dkim_out="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
dkim_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim_out}")"
"${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${dkim_record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null

terminal_send="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to terminal@example.net --kind transactional --subject Terminal --text 'terminal private body' --idempotency-key artifact-terminal-1)"
terminal_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${terminal_send}")"
"${repo_dir}/bin/kujo-email" queue lease --worker artifact-worker --now-epoch 100 --lease-seconds 60 >/dev/null
"${repo_dir}/bin/kujo-email" queue deliver-fixture \
  --message-id "${terminal_id}" --worker artifact-worker --now-epoch 100 \
  --host 127.0.0.1 --port "${fixture_port}" --server-name localhost \
  --ca-pem-path "${fixture_dir}/cert.pem" >/dev/null
"${repo_dir}/bin/kujo-email" queue apply-result --message-id "${terminal_id}" --worker artifact-worker --status-code 250 --enhanced-code 2.0.0 --now-epoch 100 >/dev/null
wait "${fixture_pid}"
fixture_pid=""

active_send="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to active@example.net --kind transactional --subject Active --text 'active private body' --idempotency-key artifact-active-1)"
active_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${active_send}")"

db_path="${KUJO_EMAIL_STATE_DIR}/email.db"
terminal_blob="$(sqlite3 "${db_path}" "SELECT path FROM message_blobs WHERE submission_id='${terminal_id}';")"
active_blob="$(sqlite3 "${db_path}" "SELECT path FROM message_blobs WHERE submission_id='${active_id}';")"
terminal_mime="$(sqlite3 "${db_path}" "SELECT mime_path FROM messages WHERE id='${terminal_id}';")"
terminal_wire="$(sqlite3 "${db_path}" "SELECT wire_path FROM messages WHERE id='${terminal_id}';")"
test -f "${terminal_blob}"
test -f "${active_blob}"
test -f "${terminal_mime}"
test -f "${terminal_wire}"
test "$(sqlite3 "${db_path}" "SELECT name FROM schema_migrations WHERE version=29;")" = "retained-message-artifact-lifecycle"

sqlite3 "${db_path}" "INSERT INTO messages (id,submission_id,tenant_id,idempotency_key,kind,sender,recipient,recipient_type,recipient_ordinal,subject,text_body,state,provider,created_at) SELECT 'em_recipient_sibling',submission_id,tenant_id,idempotency_key || ':sibling',kind,sender,'sibling@example.net','to',99,subject,'','QUEUED','other',created_at FROM messages WHERE id='${terminal_id}'; INSERT INTO queue (message_id,state,next_attempt_at) VALUES ('em_recipient_sibling','QUEUED',0);"
shared_active_plan="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
if rg -q 'MESSAGE_BLOB' <<<"${shared_active_plan}"; then exit 1; fi
test -f "${terminal_blob}"
sqlite3 "${db_path}" "UPDATE messages SET state='CANCELLED' WHERE id='em_recipient_sibling'; UPDATE queue SET state='CANCELLED' WHERE message_id='em_recipient_sibling';"

orphan_path="${KUJO_EMAIL_STATE_DIR}/outbound-wires/orphan.smtp"
printf 'orphan-wire' >"${orphan_path}"
chmod 600 "${orphan_path}"
touch -t 202001010000 "${orphan_path}"
mkdir -p "${KUJO_EMAIL_STATE_DIR}/outbound-body-sources"
chmod 700 "${KUJO_EMAIL_STATE_DIR}/outbound-body-sources"
orphan_source="${KUJO_EMAIL_STATE_DIR}/outbound-body-sources/orphan.source"
printf 'orphan-source' >"${orphan_source}"
chmod 600 "${orphan_source}"
touch -t 202001010000 "${orphan_source}"
mkdir -p "${KUJO_EMAIL_STATE_DIR}/http-upload-spool"
chmod 700 "${KUJO_EMAIL_STATE_DIR}/http-upload-spool"
interrupted_upload="${KUJO_EMAIL_STATE_DIR}/http-upload-spool/.kujo-http-upload-01234567-89ab-4def-8123-456789abcdef.body"
touch "${interrupted_upload}"
chmod 600 "${interrupted_upload}"
touch -t 202001010000 "${interrupted_upload}"

tenant_id="$(sqlite3 "${db_path}" "SELECT tenant_id FROM messages ORDER BY id LIMIT 1;")"
available_upload="${KUJO_EMAIL_STATE_DIR}/message-blobs/em_upload_available-fixture.blob"
expired_upload="${KUJO_EMAIL_STATE_DIR}/message-blobs/em_upload_expired-fixture.blob"
printf 'available-upload' >"${available_upload}"
printf 'expired-upload' >"${expired_upload}"
chmod 600 "${available_upload}" "${expired_upload}"
touch -t 202001010000 "${available_upload}" "${expired_upload}"
available_sha="$(shasum -a 256 "${available_upload}" | cut -d' ' -f1)"
expired_sha="$(shasum -a 256 "${expired_upload}" | cut -d' ' -f1)"
sqlite3 "${db_path}" "INSERT INTO uploaded_blobs (id,tenant_id,idempotency_key,request_hash,path,size,sha256,filename,content_type,state,expires_epoch,created_at) VALUES ('em_upload_available_fixture','${tenant_id}','available-fixture','request-available','${available_upload}',16,'${available_sha}','available.bin','application/octet-stream','AVAILABLE',2100000000,'2020-01-01T00:00:00Z'),('em_upload_expired_fixture','${tenant_id}','expired-fixture','request-expired','${expired_upload}',14,'${expired_sha}','expired.bin','application/octet-stream','EXPIRED',100,'2020-01-01T00:00:00Z');"

plan="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_PLANNED' <<<"${plan}"
rg -q 'MESSAGE_BLOB' <<<"${plan}"
rg -q 'MIME_BODY' <<<"${plan}"
rg -q 'SMTP_WIRE' <<<"${plan}"
rg -q 'MIME_SOURCE' <<<"${plan}"
rg -q 'HTTP_UPLOAD_SPOOL' <<<"${plan}"
rg -q 'EMAIL_ARTIFACT_ORPHAN_GRACE_EXPIRED' <<<"${plan}"
rg -q '"path_material_included": false' <<<"${plan}"
if rg -q "${fixture_dir}|terminal private body|active private body" <<<"${plan}"; then exit 1; fi
plan_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${plan}")"
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin); schema=json.load(open(sys.argv[1])); jsonschema.validate(payload["data"],schema)' "${repo_dir}/schemas/artifact-collection.schema.json" <<<"${plan}"

mismatch="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20 --plan-hash "$(printf mismatch | shasum -a 256 | cut -d' ' -f1)" --apply)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_PLAN_MISMATCH' <<<"${mismatch}"
test -f "${terminal_blob}"
test -f "${terminal_mime}"
test -f "${terminal_wire}"

applied="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20 --plan-hash "${plan_hash}" --apply)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_APPLIED' <<<"${applied}"
rg -q 'EMAIL_ARTIFACT_COLLECTED' <<<"${applied}"
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin); schema=json.load(open(sys.argv[1])); jsonschema.validate(payload["data"],schema)' "${repo_dir}/schemas/artifact-collection.schema.json" <<<"${applied}"
test ! -e "${terminal_blob}"
test ! -e "${terminal_mime}"
test ! -e "${terminal_wire}"
test ! -e "${orphan_path}"
test ! -e "${orphan_source}"
test ! -e "${interrupted_upload}"
test -f "${available_upload}"
test ! -e "${expired_upload}"
test "$(sqlite3 "${db_path}" "SELECT state FROM uploaded_blobs WHERE id='em_upload_available_fixture';")" = "AVAILABLE"
test "$(sqlite3 "${db_path}" "SELECT state FROM uploaded_blobs WHERE id='em_upload_expired_fixture';")" = "EXPIRED"
test -f "${active_blob}"
test "$(sqlite3 "${db_path}" "SELECT retention_state FROM message_blobs WHERE submission_id='${terminal_id}';")" = "DELETED"
test "$(sqlite3 "${db_path}" "SELECT retention_state FROM message_blobs WHERE submission_id='${active_id}';")" = "RETAINED"
test "$(sqlite3 "${db_path}" "SELECT mime_path IS NULL AND wire_path IS NULL AND length(mime_hash)=64 AND length(wire_hash)=64 FROM messages WHERE id='${terminal_id}';")" = "1"
test "$(sqlite3 "${db_path}" "SELECT COUNT(*) FROM artifact_collection_receipts WHERE state='DELETED';")" -ge 4

clear_plan="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
test "$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["summary"]["eligible"])' <<<"${clear_plan}")" = "0"

crash_path="${KUJO_EMAIL_STATE_DIR}/outbound-wires/crash-orphan.smtp"
printf 'crash-orphan' >"${crash_path}"
chmod 600 "${crash_path}"
touch -t 202001010000 "${crash_path}"
crash_plan="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
read -r crash_id crash_sha crash_size crash_reason <<<"$(python3 -c 'import json,sys; a=json.load(sys.stdin)["data"]["actions"][0]; print(a["artifact_id"],a["sha256"],a["size"],a["reason_code"])' <<<"${crash_plan}")"
crash_path_hash="$(printf '%s' "${crash_path}" | shasum -a 256 | cut -d' ' -f1)"
sqlite3 "${db_path}" "INSERT INTO artifact_collection_receipts (id,artifact_type,owner_id,path,path_hash,sha256,size,referenced,reason_code,state,plan_hash,planned_at) VALUES ('${crash_id}','SMTP_WIRE','orphan','${crash_path}','${crash_path_hash}','${crash_sha}',${crash_size},0,'${crash_reason}','PLANNED','crash-fixture','2026-08-31T00:00:00Z');"
unlink "${crash_path}"
reconcile_plan="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
rg -q '"action": "RECONCILE"' <<<"${reconcile_plan}"
reconcile_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${reconcile_plan}")"
reconciled="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20 --plan-hash "${reconcile_hash}" --apply)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_APPLIED' <<<"${reconciled}"
test "$(sqlite3 "${db_path}" "SELECT state FROM artifact_collection_receipts WHERE id='${crash_id}';")" = "DELETED"

sqlite3 "${db_path}" "UPDATE messages SET state='DELIVERED' WHERE id='${active_id}'; DELETE FROM queue WHERE message_id='${active_id}';"
reference_blocked="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_BLOCKED' <<<"${reference_blocked}"
rg -q 'EMAIL_ARTIFACT_REFERENCE_STATE_INVALID' <<<"${reference_blocked}"
test -f "${active_blob}"

unsafe_target="${fixture_dir}/unsafe-target"
printf unsafe >"${unsafe_target}"
ln -s "${unsafe_target}" "${KUJO_EMAIL_STATE_DIR}/outbound-wires/unsafe.smtp"
blocked="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_BLOCKED' <<<"${blocked}"
rg -q 'EMAIL_ARTIFACT_SYMLINK_DENIED' <<<"${blocked}"

malformed_upload="${KUJO_EMAIL_STATE_DIR}/http-upload-spool/.kujo-http-upload-01234567-89ab-cdef-0123-456789abcdef.body"
touch "${malformed_upload}"
chmod 600 "${malformed_upload}"
malformed_blocked="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_BLOCKED' <<<"${malformed_blocked}"
rg -q 'EMAIL_ARTIFACT_FILENAME_UNSAFE' <<<"${malformed_blocked}"

echo "artifact lifecycle checks: 52"
