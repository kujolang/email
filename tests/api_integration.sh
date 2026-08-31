#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
api_dir="$(mktemp -d)"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  rm -rf "${api_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${api_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null

port="$(python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
)"
export KUJO_EMAIL_UNSUBSCRIBE_BASE_URL="http://127.0.0.1:${port}"
export KUJO_EMAIL_UNSUBSCRIBE_SECRET="0123456789abcdef0123456789abcdef"
export KUJO_EMAIL_ALLOW_INSECURE_UNSUBSCRIBE_FIXTURE=1

primary_out="$("${repo_dir}/bin/kujo-email" credential create \
  --name api-primary \
  --scopes email:send:transactional,email:send:marketing,email:message:read-own,email:suppression:check \
  --secret-output-file "${api_dir}/primary.secret" --apply)"
primary_id="$(sed -n 's/.*"credential_id": "\([^"]*\)".*/\1/p' <<<"${primary_out}")"
primary_secret="$(<"${api_dir}/primary.secret")"

limited_out="$("${repo_dir}/bin/kujo-email" credential create \
  --name api-limited --scopes email:suppression:check \
  --secret-output-file "${api_dir}/limited.secret" --apply)"
limited_secret="$(<"${api_dir}/limited.secret")"

admin_out="$("${repo_dir}/bin/kujo-email" credential create \
  --name api-suppression-admin --scopes email:suppression:remove \
  --secret-output-file "${api_dir}/admin.secret" --apply)"
admin_id="$(sed -n 's/.*"credential_id": "\([^"]*\)".*/\1/p' <<<"${admin_out}")"
admin_secret="$(<"${api_dir}/admin.secret")"

"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port}" \
  >"${api_dir}/server.log" 2>&1 &
server_pid="$!"

for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${port}/health" >"${api_dir}/health.json" 2>/dev/null; then break; fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then
    sed -n '1,160p' "${api_dir}/server.log"
    exit 1
  fi
  sleep 0.05
done
rg -q '"status":"ok"|"status": "ok"' "${api_dir}/health.json"

message_json='{"kind":"transactional","from":"billing@example.com","to":["customer@example.net"],"subject":"Receipt","text":"Thanks"}'
unauthorized_status="$(curl --silent --output "${api_dir}/unauthorized.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/json' -H 'Idempotency-Key: api-unauthorized' \
  --data "${message_json}" "http://127.0.0.1:${port}/v1/messages")"
test "${unauthorized_status}" = "401"
rg -q 'EMAIL_AUTH_REQUIRED' "${api_dir}/unauthorized.json"

send_status="$(curl --silent --output "${api_dir}/send.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-order-1' -H 'X-Request-Id: request-api-1' \
  --data "${message_json}" "http://127.0.0.1:${port}/v1/messages")"
test "${send_status}" = "202"
rg -q '"schema":"dev.kujolang.email.api.v1"|"schema": "dev.kujolang.email.api.v1"' "${api_dir}/send.json"
rg -q '"request_id":"request-api-1"|"request_id": "request-api-1"' "${api_dir}/send.json"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <"${api_dir}/send.json")"

replay_status="$(curl --silent --output "${api_dir}/replay.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-order-1' --data "${message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/replay.json"

trace_status="$(curl --silent --output "${api_dir}/trace.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" \
  "http://127.0.0.1:${port}/v1/messages/${message_id}/trace")"
test "${trace_status}" = "200"
rg -q '"body_included":false|"body_included": false' "${api_dir}/trace.json"

denied_status="$(curl --silent --output "${api_dir}/scope-denied.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${limited_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-denied-1' --data "${message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${denied_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${api_dir}/scope-denied.json"

unknown_status="$(curl --silent --output "${api_dir}/unknown-field.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-unknown-1' --data '{"kind":"transactional","from":"billing@example.com","to":["customer@example.net"],"subject":"Receipt","unknown":true}' \
  "http://127.0.0.1:${port}/v1/messages")"
test "${unknown_status}" = "422"
rg -q 'EMAIL_SUBMISSION_FIELD_UNKNOWN' "${api_dir}/unknown-field.json"

content_type_status="$(curl --silent --output "${api_dir}/content-type.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: text/plain' \
  -H 'Idempotency-Key: api-content-type-1' --data "${message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${content_type_status}" = "415"
rg -q 'EMAIL_REQUEST_CONTENT_TYPE_REQUIRED' "${api_dir}/content-type.json"

python3 - "${api_dir}/oversized.bin" <<'PY'
import pathlib
import sys
pathlib.Path(sys.argv[1]).write_bytes(b"x" * (8 * 1024 * 1024 + 1))
PY
oversized_status="$(curl --silent --output "${api_dir}/oversized.txt" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data-binary "@${api_dir}/oversized.bin" "http://127.0.0.1:${port}/v1/messages")"
test "${oversized_status}" = "413"
rg -q 'Payload Too Large' "${api_dir}/oversized.txt"

marketing_json='{"kind":"marketing","from":"news@example.com","to":["subscriber@example.net"],"subject":"News","text":"Update","consent_ref":"list:customers"}'
marketing_status="$(curl --silent --output "${api_dir}/marketing.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-campaign-1' --data "${marketing_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${marketing_status}" = "202"
rg -q '"one_click_unsubscribe":true|"one_click_unsubscribe": true' "${api_dir}/marketing.json"
rg -q '"visible_unsubscribe":true|"visible_unsubscribe": true' "${api_dir}/marketing.json"
marketing_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <"${api_dir}/marketing.json")"
visible_body="$(sqlite3 "${api_dir}/state/email.db" "SELECT text_body FROM messages WHERE id='${marketing_id}';")"
rg -q '^Update' <<<"${visible_body}"
rg -q "Unsubscribe: http://127.0.0.1:${port}/v1/unsubscribe/" <<<"${visible_body}"
unsubscribe_token="$(python3 - "${marketing_id}" <<'PY'
import hashlib, hmac, sys
secret = b"0123456789abcdef0123456789abcdef"
material = f"v1\ndefault\nsubscriber@example.net\n{sys.argv[1]}".encode()
print(hmac.new(secret, material, hashlib.sha256).hexdigest())
PY
)"
bad_unsubscribe_status="$(curl --silent --output "${api_dir}/unsubscribe-bad.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/x-www-form-urlencoded' --data 'wrong=value' \
  "http://127.0.0.1:${port}/v1/unsubscribe/${unsubscribe_token}")"
test "${bad_unsubscribe_status}" = "400"
rg -q 'EMAIL_UNSUBSCRIBE_BODY_INVALID' "${api_dir}/unsubscribe-bad.json"
unsubscribe_status="$(curl --silent --output "${api_dir}/unsubscribe.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/x-www-form-urlencoded' --data 'List-Unsubscribe=One-Click' \
  "http://127.0.0.1:${port}/v1/unsubscribe/${unsubscribe_token}")"
test "${unsubscribe_status}" = "200"
rg -q '"state":"SUPPRESSED"|"state": "SUPPRESSED"' "${api_dir}/unsubscribe.json"
replay_unsubscribe_status="$(curl --silent --output "${api_dir}/unsubscribe-replay.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/x-www-form-urlencoded' --data 'List-Unsubscribe=One-Click' \
  "http://127.0.0.1:${port}/v1/unsubscribe/${unsubscribe_token}")"
test "${replay_unsubscribe_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/unsubscribe-replay.json"
curl --silent --fail -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net"}' "http://127.0.0.1:${port}/v1/suppressions/check" >"${api_dir}/unsubscribe-suppression.json"
rg -q 'EMAIL_SUPPRESSED_UNSUBSCRIBE' "${api_dir}/unsubscribe-suppression.json"
curl --silent --fail -H "Authorization: Bearer ${primary_secret}" \
  "http://127.0.0.1:${port}/v1/messages/${marketing_id}/trace" >"${api_dir}/unsubscribe-trace.json"
rg -q 'email.unsubscribed' "${api_dir}/unsubscribe-trace.json"

remove_denied_status="$(curl --silent --output "${api_dir}/remove-denied.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net","audit_reason":"verified re-consent"}' \
  "http://127.0.0.1:${port}/v1/suppressions/remove")"
test "${remove_denied_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${api_dir}/remove-denied.json"
remove_status="$(curl --silent --output "${api_dir}/remove.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${admin_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net","audit_reason":"verified re-consent"}' \
  "http://127.0.0.1:${port}/v1/suppressions/remove")"
test "${remove_status}" = "200"
rg -q '"audit_recorded":true|"audit_recorded": true' "${api_dir}/remove.json"
rg -q '"removed":true|"removed": true' "${api_dir}/remove.json"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM audit_records WHERE actor_credential_id='${admin_id}' AND action='suppression.remove' AND target_id='subscriber@example.net' AND reason='verified re-consent';")" = "1"
curl --silent --fail -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net"}' "http://127.0.0.1:${port}/v1/suppressions/check" >"${api_dir}/removed-check.json"
rg -q 'EMAIL_SUPPRESSION_CLEAR' "${api_dir}/removed-check.json"
remove_replay_status="$(curl --silent --output "${api_dir}/remove-replay.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${admin_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net","audit_reason":"verified re-consent"}' \
  "http://127.0.0.1:${port}/v1/suppressions/remove")"
test "${remove_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/remove-replay.json"
test "$(sqlite3 "${api_dir}/state/email.db" 'SELECT COUNT(*) FROM audit_records;')" = "1"

"${repo_dir}/bin/kujo-email" credential revoke --id "${primary_id}" \
  --audit-reason api-test-complete --apply >/dev/null
revoked_status="$(curl --silent --output "${api_dir}/revoked.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" \
  "http://127.0.0.1:${port}/v1/messages/${message_id}/trace")"
test "${revoked_status}" = "401"
rg -q 'EMAIL_AUTH_REVOKED' "${api_dir}/revoked.json"

echo "api integration tests: 51 passed"
