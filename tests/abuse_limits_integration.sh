#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
api_pid=""
smtp_pid=""
cleanup() {
  for pid in "${api_pid}" "${smtp_pid}"; do
    if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
      kill "${pid}" 2>/dev/null || true
      wait "${pid}" 2>/dev/null || true
    fi
  done
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_NOW="2026-09-04T12:00:00Z"
export KUJO_EMAIL_NOW_EPOCH="1788523200"

set_limit() {
  local state="$1" scope="$2" key="$3" window="$4" maximum="$5" reason="$6"
  local plan plan_hash receipt
  plan="$(KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" limit set --scope "${scope}" --key "${key}" --window-seconds "${window}" --max-recipients "${maximum}" --audit-reason "${reason}")"
  plan_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${plan}")"
  python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(sys.stdin)["data"],json.load(open(sys.argv[1])))' "${repo_dir}/schemas/send-limit-plan.schema.json" <<<"${plan}"
  receipt="$(KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" limit set --scope "${scope}" --key "${key}" --window-seconds "${window}" --max-recipients "${maximum}" --audit-reason "${reason}" --plan-hash "${plan_hash}" --apply)"
  python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(sys.stdin)["data"],json.load(open(sys.argv[1])))' "${repo_dir}/schemas/send-limit-receipt.schema.json" <<<"${receipt}"
}

# New tenants, domains and credentials always receive versioned conservative
# limits. Plan hashes bind every operator mutation.
cli_state="${fixture_dir}/cli-state"
KUJO_EMAIL_STATE_DIR="${cli_state}" "${repo_dir}/bin/kujo-email" init example.com >/dev/null
KUJO_EMAIL_STATE_DIR="${cli_state}" "${repo_dir}/bin/kujo-email" limit list >"${fixture_dir}/limits.json"
python3 - "${fixture_dir}/limits.json" "${repo_dir}/schemas/send-limits.schema.json" <<'PY'
import json, jsonschema, sys
value = json.load(open(sys.argv[1]))["data"]
jsonschema.validate(value, json.load(open(sys.argv[2])))
assert len(value["policies"]) == 6
assert {(p["scope_type"], p["window_seconds"], p["max_recipients"]) for p in value["policies"]} == {
    ("tenant", 300, 100), ("tenant", 3600, 1000),
    ("domain", 300, 50), ("domain", 3600, 500),
    ("destination", 300, 25), ("destination", 3600, 250),
}
PY

set_limit "${cli_state}" tenant '*' 300 1 'concurrent tenant gate fixture'
KUJO_EMAIL_STATE_DIR="${cli_state}" "${repo_dir}/bin/kujo-email" send --from billing@example.com --to one@example.net --kind transactional --subject One --text Body --idempotency-key concurrent-one >"${fixture_dir}/concurrent-one.json" &
pid_one="$!"
KUJO_EMAIL_STATE_DIR="${cli_state}" "${repo_dir}/bin/kujo-email" send --from billing@example.com --to two@example.net --kind transactional --subject Two --text Body --idempotency-key concurrent-two >"${fixture_dir}/concurrent-two.json" &
pid_two="$!"
wait "${pid_one}"
wait "${pid_two}"
python3 - "${fixture_dir}/concurrent-one.json" "${fixture_dir}/concurrent-two.json" <<'PY'
import json, sys
values = [json.load(open(path)) for path in sys.argv[1:]]
assert sorted(v["ok"] for v in values) == [False, True]
denied = next(v for v in values if not v["ok"])["data"]
assert denied["code"] == "EMAIL_SEND_LIMIT_EXCEEDED"
assert denied["scope_type"] == "tenant" and denied["limit"] == 1
assert denied["retry_after_seconds"] == 300
assert denied["secret_material_included"] is False
PY
test "$(sqlite3 "${cli_state}/email.db" 'SELECT COUNT(*) FROM messages;')" = "1"
test "$(sqlite3 "${cli_state}/email.db" "SELECT COUNT(*) FROM send_limit_decisions WHERE outcome='DENIED';")" = "1"
KUJO_EMAIL_STATE_DIR="${cli_state}" "${repo_dir}/bin/kujo-email" limit decisions >"${fixture_dir}/decisions.json"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1]))["data"],json.load(open(sys.argv[2])))' "${fixture_dir}/decisions.json" "${repo_dir}/schemas/send-limit-decisions.schema.json"

# A wildcard destination policy maintains an independent atomic bucket for
# each destination domain.
destination_state="${fixture_dir}/destination-state"
KUJO_EMAIL_STATE_DIR="${destination_state}" "${repo_dir}/bin/kujo-email" init example.com >/dev/null
set_limit "${destination_state}" destination '*' 300 1 'destination isolation fixture'
KUJO_EMAIL_STATE_DIR="${destination_state}" "${repo_dir}/bin/kujo-email" send --from billing@example.com --to a@alpha.test --kind transactional --subject A --text Body --idempotency-key destination-a >/dev/null
KUJO_EMAIL_STATE_DIR="${destination_state}" "${repo_dir}/bin/kujo-email" send --from billing@example.com --to b@beta.test --kind transactional --subject B --text Body --idempotency-key destination-b >/dev/null
KUJO_EMAIL_STATE_DIR="${destination_state}" "${repo_dir}/bin/kujo-email" send --from billing@example.com --to c@alpha.test --kind transactional --subject C --text Body --idempotency-key destination-c >"${fixture_dir}/destination-denied.json"
rg -q 'EMAIL_SEND_LIMIT_EXCEEDED' "${fixture_dir}/destination-denied.json"
rg -q 'alpha.test' "${fixture_dir}/destination-denied.json"
test "$(sqlite3 "${destination_state}/email.db" 'SELECT COUNT(*) FROM messages;')" = "2"
remove_plan="$(KUJO_EMAIL_STATE_DIR="${destination_state}" "${repo_dir}/bin/kujo-email" limit remove --scope destination --key '*' --window-seconds 300 --audit-reason 'retire destination fixture policy')"
remove_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${remove_plan}")"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(sys.stdin)["data"],json.load(open(sys.argv[1])))' "${repo_dir}/schemas/send-limit-plan.schema.json" <<<"${remove_plan}"
KUJO_EMAIL_STATE_DIR="${destination_state}" "${repo_dir}/bin/kujo-email" limit remove --scope destination --key '*' --window-seconds 300 --audit-reason 'retire destination fixture policy' --plan-hash deadbeef --apply >"${fixture_dir}/bad-plan.json"
rg -q 'EMAIL_SEND_LIMIT_PLAN_HASH_REQUIRED' "${fixture_dir}/bad-plan.json"
test "$(sqlite3 "${destination_state}/email.db" "SELECT state FROM send_limit_policies WHERE scope_type='destination' AND scope_key='*' AND window_seconds=300;")" = "ACTIVE"
remove_receipt="$(KUJO_EMAIL_STATE_DIR="${destination_state}" "${repo_dir}/bin/kujo-email" limit remove --scope destination --key '*' --window-seconds 300 --audit-reason 'retire destination fixture policy' --plan-hash "${remove_hash}" --apply)"
python3 -c 'import json,jsonschema,sys; value=json.load(sys.stdin)["data"]; jsonschema.validate(value,json.load(open(sys.argv[1]))); assert value["state"] == "DISABLED"' "${repo_dir}/schemas/send-limit-receipt.schema.json" <<<"${remove_receipt}"

# Authenticated HTTP submission charges the exact credential and idempotent
# replay does not charge it twice.
api_state="${fixture_dir}/api-state"
export KUJO_EMAIL_STATE_DIR="${api_state}"
"${repo_dir}/bin/kujo-email" init example.com >/dev/null
credential_out="$("${repo_dir}/bin/kujo-email" credential create --name limited-api --scopes email:send:transactional --secret-output-file "${fixture_dir}/api.secret" --apply)"
credential_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["credential_id"])' <<<"${credential_out}")"
credential_secret="$(<"${fixture_dir}/api.secret")"
set_limit "${api_state}" credential "${credential_id}" 300 1 'credential API limit fixture'
api_port="$(python3 - <<'PY'
import socket
s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()
PY
)"
"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${api_port}" >"${fixture_dir}/api.log" 2>&1 &
api_pid="$!"
for _ in $(seq 1 200); do curl -fsS "http://127.0.0.1:${api_port}/health" >/dev/null 2>&1 && break; sleep 0.05; done
body='{"kind":"transactional","from":"billing@example.com","to":["one@external.test"],"subject":"Receipt","text":"Body"}'
status="$(curl -sS -o "${fixture_dir}/api-first.json" -w '%{http_code}' -H "Authorization: Bearer ${credential_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: api-first' --data "${body}" "http://127.0.0.1:${api_port}/v1/messages")"
test "${status}" = "202"
status="$(curl -sS -o "${fixture_dir}/api-replay.json" -w '%{http_code}' -H "Authorization: Bearer ${credential_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: api-first' --data "${body}" "http://127.0.0.1:${api_port}/v1/messages")"
test "${status}" = "200"
status="$(curl -sS -o "${fixture_dir}/api-denied.json" -w '%{http_code}' -H "Authorization: Bearer ${credential_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: api-second' --data "${body}" "http://127.0.0.1:${api_port}/v1/messages")"
test "${status}" = "429"
rg -q 'EMAIL_SEND_LIMIT_EXCEEDED' "${fixture_dir}/api-denied.json"
test "$(sqlite3 "${api_state}/email.db" "SELECT accepted_recipients FROM send_limit_buckets WHERE policy_id=(SELECT id FROM send_limit_policies WHERE scope_type='credential' AND scope_key='${credential_id}' AND window_seconds=300);")" = "1"
kill "${api_pid}" 2>/dev/null || true
wait "${api_pid}" 2>/dev/null || true
api_pid=""

# SMTP AUTH uses the same credential policy and returns a temporary enhanced
# status before a second message enters the queue.
smtp_state="${fixture_dir}/smtp-state"
export KUJO_EMAIL_STATE_DIR="${smtp_state}"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1
"${repo_dir}/bin/kujo-email" init example.com >/dev/null
smtp_credential_out="$("${repo_dir}/bin/kujo-email" credential create --name limited-smtp --scopes email:send:transactional --secret-output-file "${fixture_dir}/smtp.secret" --apply)"
smtp_credential_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["credential_id"])' <<<"${smtp_credential_out}")"
smtp_credential_secret="$(<"${fixture_dir}/smtp.secret")"
set_limit "${smtp_state}" credential "${smtp_credential_id}" 300 1 'credential SMTP limit fixture'
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -addext subjectAltName=DNS:localhost -keyout "${fixture_dir}/smtp-key.pem" -out "${fixture_dir}/smtp-cert.pem" >/dev/null 2>&1
chmod 600 "${fixture_dir}/smtp-key.pem"
smtp_port="$(python3 - <<'PY'
import socket
s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()
PY
)"
"${repo_dir}/bin/kujo-email" server smtp-submission --host 127.0.0.1 --port "${smtp_port}" --smtp-host mail.example.com --max-connections 1 --certificate-path "${fixture_dir}/smtp-cert.pem" --private-key-path "${fixture_dir}/smtp-key.pem" --read-timeout-ms 5000 --write-timeout-ms 5000 >"${fixture_dir}/smtp.json" 2>"${fixture_dir}/smtp.err" &
smtp_pid="$!"
python3 - "${smtp_port}" "${fixture_dir}/smtp-cert.pem" "${smtp_credential_id}" "${smtp_credential_secret}" <<'PY'
import smtplib, ssl, sys, time
port=int(sys.argv[1]); context=ssl.create_default_context(cafile=sys.argv[2]); credential,secret=sys.argv[3:]
deadline=time.monotonic()+60
while time.monotonic()<deadline:
    try:
        client=smtplib.SMTP("localhost",port,timeout=5); break
    except OSError: time.sleep(.05)
else: raise AssertionError("SMTP fixture unavailable")
client.ehlo(); client.starttls(context=context); client.ehlo(); client.login(credential,secret)
message="Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: billing@example.com\r\nTo: one@external.test\r\nSubject: One\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: 7bit\r\n\r\nBody\r\n"
assert client.sendmail("billing@example.com",["one@external.test"],message)=={}
code,response=client.mail("billing@example.com"); assert code==250
code,response=client.rcpt("two@external.test"); assert code==250
code,response=client.data(message); assert code==452 and b"EMAIL_SEND_LIMIT_EXCEEDED" in response
client.close()
PY
wait "${smtp_pid}"
smtp_pid=""
test "$(sqlite3 "${smtp_state}/email.db" 'SELECT COUNT(*) FROM messages;')" = "1"
test "$(sqlite3 "${smtp_state}/email.db" "SELECT COUNT(*) FROM send_limit_decisions WHERE outcome='DENIED' AND credential_id='${smtp_credential_id}';")" = "1"

echo "abuse send-limit integration tests: 46 passed"
