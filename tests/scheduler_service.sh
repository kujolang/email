#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
fixture_pid=""
cleanup() {
  if [[ -n "${fixture_pid}" ]] && kill -0 "${fixture_pid}" 2>/dev/null; then kill "${fixture_pid}" 2>/dev/null || true; wait "${fixture_pid}" 2>/dev/null || true; fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_KUJO_BIN="${KUJO_BIN}"
export KUJO_EMAIL_ENTRY_PATH="${repo_dir}/src/main.kujo"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-03T00:00:00Z"
export KUJO_EMAIL_WIRE_DATE="Thu, 03 Sep 2026 00:00:00 +0000"
export KUJO_EMAIL_ALLOW_SCHEDULER_PRIVATE_FIXTURE=1

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1

credential="${fixture_dir}/relay.json"
printf '%s\n' '{"username":"scheduler-user","password":"scheduler-password"}' >"${credential}"
chmod 600 "${credential}"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
dkim="$(${repo_dir}/bin/kujo-email key rotate --domain example.com --selector k1)"
record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim}")"
KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null

python3 "${repo_dir}/tests/smtp_multi_fixture.py" \
  --port-file "${fixture_dir}/port" --cert "${fixture_dir}/cert.pem" --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/transcript.json" --sessions 3 \
  --ready-file "${fixture_dir}/ready" \
  --auth-username scheduler-user --auth-password scheduler-password &
fixture_pid="$!"
for _ in $(seq 1 100); do [[ -s "${fixture_dir}/port" ]] && break; sleep 0.05; done
test -s "${fixture_dir}/port"
port="$(<"${fixture_dir}/port")"
"${repo_dir}/bin/kujo-email" relay add --name scheduler-relay --host 127.0.0.1 --port "${port}" --server-name localhost --credential-file "${credential}" --apply >/dev/null

sent="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to receiver@gmail.com --kind transactional --subject Scheduler --text delivery --idempotency-key scheduler-1)"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${sent}")"
second_sent="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to receiver@yahoo.com --kind transactional --subject Scheduler-Second --text delivery --idempotency-key scheduler-1b)"
second_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${second_sent}")"
third_sent="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to third@yahoo.com --kind transactional --subject Scheduler-Third --text delivery --idempotency-key scheduler-1c)"
third_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${third_sent}")"

direct_worker="$(${repo_dir}/bin/kujo-email server scheduler-worker)"
rg -q 'EMAIL_SCHEDULER_WORKER_DIRECT_INVOCATION_DENIED' <<<"${direct_worker}"

disabled="$(${repo_dir}/bin/kujo-email server scheduler-service --route-mode relay --relay scheduler-relay --max-messages 1 --max-concurrency 1 --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q 'EMAIL_SCHEDULER_SERVICE_DISABLED' <<<"${disabled}"

# A zero worker quota means unlimited work. A finite budget smaller than the
# concurrency ceiling must not create zero-quota workers that drain this queue.
# Use a healthy local reputation fixture so a separate new-domain concurrency
# guard cannot mask the scheduler's own message-budget defect.
"${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination all --kind all \
  --attempted 10 --accepted 10 --baseline-concurrency 4 --apply >/dev/null
KUJO_EMAIL_NOW="2026-09-03T00:00:01Z" "${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination all --kind all \
  --attempted 10 --accepted 10 --baseline-concurrency 4 --apply >/dev/null
touch "${fixture_dir}/ready"
bounded="$(KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" server scheduler-service \
  --name bounded --route-mode relay --relay scheduler-relay --max-messages 1 --max-concurrency 4 \
  --max-restarts 0 --max-idle-polls 1 --poll-interval-ms 10 --lease-seconds 30 --child-timeout-ms 180000 \
  --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem")"
python3 -c 'import json,jsonschema,sys; p=json.load(sys.stdin); assert p["ok"],p["data"]["code"]; d=p["data"]; assert d["processed"] == 1, ("finite scheduler budget violated",d); assert d["max_concurrency"] == 4 and len(d["workers"]) == 1; jsonschema.validate(d,json.load(open(sys.argv[1])))' "${repo_dir}/schemas/scheduler-service.schema.json" <<<"${bounded}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM messages WHERE state='DELIVERED';")" = "1"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM queue WHERE state='QUEUED';")" = "2"

result="$(KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" server scheduler-service \
  --name outbound --route-mode relay --relay scheduler-relay --max-messages 2 --max-concurrency 1 \
  --max-restarts 2 --max-idle-polls 1 --poll-interval-ms 10 --lease-seconds 30 --child-timeout-ms 180000 \
  --fixture-epoch 100 --ca-pem-path "${fixture_dir}/cert.pem")"
if ! rg -q 'EMAIL_SCHEDULER_SERVICE_COMPLETE' <<<"${result}"; then printf '%s\n' "${result}" >&2; exit 1; fi
rg -q '"processed": 2' <<<"${result}"
rg -q '"restarts": 0' <<<"${result}"
if rg -q 'scheduler-user|scheduler-password' <<<"${result}"; then exit 1; fi
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin)["data"]; schema=json.load(open(sys.argv[1])); jsonschema.validate(payload,schema)' "${repo_dir}/schemas/scheduler-service.schema.json" <<<"${result}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM messages WHERE id IN ('${message_id}','${second_id}','${third_id}') AND state='DELIVERED';")" = "3"
test "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["sessions"]))' "${fixture_dir}/transcript.json")" = "3"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM scheduler_worker_events WHERE event_code='EMAIL_SCHEDULER_MESSAGE_COMPLETED';")" = "3"
wait "${fixture_pid}"
fixture_pid=""

status="$(${repo_dir}/bin/kujo-email server control status --service-id scheduler:outbound)"
rg -q '"state": "STOPPED"' <<<"${status}"
rg -q '"processed": 2' <<<"${status}"

pause_plan="$(${repo_dir}/bin/kujo-email server control pause --service-id scheduler:outbound --reason maintenance)"
rg -q 'EMAIL_SCHEDULER_SERVICE_CONTROL_PLANNED' <<<"${pause_plan}"
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin)["data"]; schema=json.load(open(sys.argv[1])); jsonschema.validate(payload,schema)' "${repo_dir}/schemas/scheduler-service-control.schema.json" <<<"${pause_plan}"
pause_apply="$(${repo_dir}/bin/kujo-email server control pause --service-id scheduler:outbound --reason maintenance --apply)"
rg -q '"state": "PAUSED"' <<<"${pause_apply}"
resume="$(${repo_dir}/bin/kujo-email server control resume --service-id scheduler:outbound --reason verified --apply)"
rg -q '"state": "RUNNING"' <<<"${resume}"

# A delivery child killed only after the fixture observes MAIL FROM is contained
# by the supervisor. The durable execution is later recovered to quarantine
# rather than being blindly retried. Synchronizing on the immutable-execution
# boundary keeps this crash test independent of process startup speed.
python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/hang-port" --cert "${fixture_dir}/cert.pem" --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/hang-transcript.json" --auth-username scheduler-user --auth-password scheduler-password \
  --hang-before-mail-response "${fixture_dir}/mail-started" --hang-seconds 120 &
fixture_pid="$!"
for _ in $(seq 1 100); do [[ -s "${fixture_dir}/hang-port" ]] && break; sleep 0.05; done
hang_port="$(<"${fixture_dir}/hang-port")"
"${repo_dir}/bin/kujo-email" relay remove --name scheduler-relay --reason fixture-rotation --apply >/dev/null
"${repo_dir}/bin/kujo-email" relay add --name scheduler-hang --host 127.0.0.1 --port "${hang_port}" --server-name localhost --credential-file "${credential}" --apply >/dev/null
crash_sent="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to second@yahoo.com --kind transactional --subject Scheduler-Crash --text recovery --idempotency-key scheduler-2)"
crash_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${crash_sent}")"
degraded_path="${fixture_dir}/degraded.json"
KUJO_EMAIL_ENABLE_SCHEDULER_SERVICE=1 KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" server scheduler-service \
  --name crash --route-mode relay --relay scheduler-hang --max-messages 1 --max-concurrency 1 \
  --max-restarts 0 --max-idle-polls 1 --poll-interval-ms 10 --lease-seconds 5 --child-timeout-ms 180000 \
  --fixture-epoch 200 --ca-pem-path "${fixture_dir}/cert.pem" >"${degraded_path}" &
scheduler_pid="$!"
for _ in $(seq 1 1200); do [[ -s "${fixture_dir}/mail-started" ]] && break; sleep 0.05; done
test -s "${fixture_dir}/mail-started"
worker_pid="$(pgrep -P "${scheduler_pid}" | head -n 1 || true)"
test -n "${worker_pid}"
kill "${worker_pid}"
wait "${scheduler_pid}"
degraded="$(<"${degraded_path}")"
rg -q 'EMAIL_SCHEDULER_WORKER_FAILED' <<<"${degraded}"
rg -q 'EMAIL_SCHEDULER_CHILD_EXIT_FAILED' <<<"${degraded}"
kill "${fixture_pid}" 2>/dev/null || true
wait "${fixture_pid}" 2>/dev/null || true
fixture_pid=""
recovered="$(${repo_dir}/bin/kujo-email queue recover --now-epoch 205)"
rg -q '"recovered": 1' <<<"${recovered}"
trace="$(${repo_dir}/bin/kujo-email trace "${crash_id}")"
rg -q 'EMAIL_DELIVERY_EXECUTION_INTERRUPTED' <<<"${trace}"
rg -q '"state": "QUARANTINED"' <<<"${trace}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM scheduler_service_controls WHERE service_id='scheduler:crash';")" = "DEGRADED"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT restarts || ':' || state FROM scheduler_worker_heartbeats WHERE service_id='scheduler:crash' AND worker_id=1;")" = "1:RESTARTING"

echo "scheduler service tests: passed (including finite budget below concurrency ceiling)"
