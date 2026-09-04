#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
api_pid=""
cleanup() {
  if [[ -n "${api_pid}" ]] && kill -0 "${api_pid}" 2>/dev/null; then kill "${api_pid}" 2>/dev/null || true; wait "${api_pid}" 2>/dev/null || true; fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-04T22:00:00Z"

free_port() {
  python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
}

api() {
  local secret="$1" method="$2" path="$3" body="${4:-}"
  if [[ -n "${body}" ]]; then
    curl --silent --show-error -H "Authorization: Bearer ${secret}" -H 'Content-Type: application/json' -X "${method}" --data "${body}" "http://127.0.0.1:${api_port}${path}"
  else
    curl --silent --show-error -H "Authorization: Bearer ${secret}" -X "${method}" "http://127.0.0.1:${api_port}${path}"
  fi
}

"${repo_dir}/bin/kujo-email" init alpha.example --tenant tenant-alpha >/dev/null
"${repo_dir}/bin/kujo-email" init beta.example --tenant tenant-beta >/dev/null
scopes='email:send:transactional,email:message:read-own,email:domain:read,email:reputation:read,email:queue:read,email:events:read,email:suppression:check,email:suppression:remove,email:dns:read,email:doctor:read,email:blob:write'
"${repo_dir}/bin/kujo-email" credential create --tenant tenant-alpha --name alpha-api --scopes "${scopes}" --secret-output-file "${fixture_dir}/alpha.secret" --apply >/dev/null
"${repo_dir}/bin/kujo-email" credential create --tenant tenant-beta --name beta-api --scopes "${scopes}" --secret-output-file "${fixture_dir}/beta.secret" --apply >/dev/null
alpha_secret="$(<"${fixture_dir}/alpha.secret")"
beta_secret="$(<"${fixture_dir}/beta.secret")"

api_port="$(free_port)"
"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${api_port}" >"${fixture_dir}/api.log" 2>&1 &
api_pid="$!"
for _ in $(seq 1 300); do
  if curl --silent --fail "http://127.0.0.1:${api_port}/health" >/dev/null 2>&1; then break; fi
  kill -0 "${api_pid}" 2>/dev/null || { sed -n '1,120p' "${fixture_dir}/api.log"; exit 1; }
  sleep 0.05
done

alpha_send="$(curl --silent --show-error -H "Authorization: Bearer ${alpha_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: alpha-message' --data '{"kind":"transactional","from":"sender@alpha.example","to":["alpha-recipient@example.net"],"subject":"Alpha","text":"alpha-private-body"}' "http://127.0.0.1:${api_port}/v1/messages")"
beta_send="$(curl --silent --show-error -H "Authorization: Bearer ${beta_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: beta-message' --data '{"kind":"transactional","from":"sender@beta.example","to":["beta-recipient@example.net"],"subject":"Beta","text":"beta-private-body"}' "http://127.0.0.1:${api_port}/v1/messages")"
alpha_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <<<"${alpha_send}")"
beta_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <<<"${beta_send}")"

alpha_domains="$(api "${alpha_secret}" GET /v1/domains)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; assert [x["domain"] for x in r["domains"]] == ["alpha.example"]' <<<"${alpha_domains}"
alpha_health="$(api "${alpha_secret}" POST /v1/domains/health '{"observed_epoch":1788559200}')"
python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; assert [x["domain"] for x in r["domains"]] == ["alpha.example"]' <<<"${alpha_health}"
cross_health="$(api "${alpha_secret}" POST /v1/domains/health '{"domain":"beta.example"}')"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert not d["ok"] and d["data"]["result"]["code"] == "EMAIL_DOMAIN_UNKNOWN"' <<<"${cross_health}"

cross_trace="$(api "${alpha_secret}" GET "/v1/messages/${beta_id}/trace")"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert not d["ok"] and d["data"]["result"]["code"] == "EMAIL_MESSAGE_UNKNOWN"' <<<"${cross_trace}"
alpha_trace="$(api "${alpha_secret}" GET "/v1/messages/${alpha_id}/trace")"
python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; assert r["message"]["id"] == sys.argv[1] and not r["body_included"]' "${alpha_id}" <<<"${alpha_trace}"

alpha_queue="$(api "${alpha_secret}" GET /v1/queue/status)"
beta_queue="$(api "${beta_secret}" GET /v1/queue/status)"
python3 -c 'import json,sys; assert json.load(sys.stdin)["data"]["result"]["total"] == 1' <<<"${alpha_queue}"
python3 -c 'import json,sys; assert json.load(sys.stdin)["data"]["result"]["total"] == 1' <<<"${beta_queue}"
alpha_events="$(api "${alpha_secret}" POST /v1/events/query '{"limit":200}')"
python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; assert any(e["message_id"] == sys.argv[1] for e in r["events"]); assert all(e["message_id"] != sys.argv[2] for e in r["events"])' "${alpha_id}" "${beta_id}" <<<"${alpha_events}"

cross_rep="$(api "${alpha_secret}" POST /v1/reputation/query '{"domain":"beta.example"}')"
cross_dns="$(api "${alpha_secret}" POST /v1/dns/plan '{"domain":"beta.example","current_records":[]}')"
python3 -c 'import json,sys; assert json.load(sys.stdin)["data"]["result"]["code"] == "EMAIL_DOMAIN_UNKNOWN"' <<<"${cross_rep}"
python3 -c 'import json,sys; assert json.load(sys.stdin)["data"]["result"]["code"] == "EMAIL_DOMAIN_UNKNOWN"' <<<"${cross_dns}"
alpha_doctor="$(api "${alpha_secret}" POST /v1/doctor '{"observed_epoch":1788559200}')"
python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; assert [x["domain"] for x in r["domains"]] == ["alpha.example"] and r["read_only"]' <<<"${alpha_doctor}"

"${repo_dir}/bin/kujo-email" suppression add --tenant tenant-beta --recipient shared@example.net --reason complaint >/dev/null
alpha_clear="$(api "${alpha_secret}" POST /v1/suppressions/check '{"recipient":"shared@example.net"}')"
beta_blocked="$(api "${beta_secret}" POST /v1/suppressions/check '{"recipient":"shared@example.net"}')"
python3 -c 'import json,sys; assert not json.load(sys.stdin)["data"]["result"]["suppressed"]' <<<"${alpha_clear}"
python3 -c 'import json,sys; assert json.load(sys.stdin)["data"]["result"]["suppressed"]' <<<"${beta_blocked}"
alpha_remove="$(api "${alpha_secret}" POST /v1/suppressions/remove '{"recipient":"shared@example.net","audit_reason":"tenant isolation negative test"}')"
python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; assert not r["removed"] and r["idempotent_replay"]' <<<"${alpha_remove}"
beta_still_blocked="$(api "${beta_secret}" POST /v1/suppressions/check '{"recipient":"shared@example.net"}')"
python3 -c 'import json,sys; assert json.load(sys.stdin)["data"]["result"]["suppressed"]' <<<"${beta_still_blocked}"

cross_sender="$(curl --silent --show-error -H "Authorization: Bearer ${alpha_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: cross-sender' --data '{"kind":"transactional","from":"sender@beta.example","to":["recipient@example.net"],"subject":"Denied","text":"must-not-persist"}' "http://127.0.0.1:${api_port}/v1/messages")"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert not d["ok"] and d["data"]["result"]["code"] == "EMAIL_SENDER_IDENTITY_UNAUTHORIZED"' <<<"${cross_sender}"

beta_upload="$(curl --silent --show-error -X PUT -H "Authorization: Bearer ${beta_secret}" -H 'Idempotency-Key: beta-blob' -H 'X-Kujo-Filename: beta.txt' -H 'Content-Type: text/plain' --data-binary 'beta-private-attachment' "http://127.0.0.1:${api_port}/v1/blobs")"
beta_upload_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["upload_id"])' <<<"${beta_upload}")"
cross_blob="$(curl --silent --show-error -H "Authorization: Bearer ${alpha_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: cross-blob' --data "{\"kind\":\"transactional\",\"from\":\"sender@alpha.example\",\"to\":[\"recipient@example.net\"],\"subject\":\"Denied blob\",\"text\":\"body\",\"attachments\":[{\"upload_id\":\"${beta_upload_id}\"}]}" "http://127.0.0.1:${api_port}/v1/messages")"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert not d["ok"] and d["data"]["result"]["code"] == "EMAIL_MESSAGE_ATTACHMENT_UPLOAD_UNAVAILABLE"' <<<"${cross_blob}"

if rg -F 'alpha-private-body|beta-private-body|beta-private-attachment' "${fixture_dir}/api.log" >/dev/null; then exit 1; fi
echo "tenant isolation integration tests: 26 passed"
