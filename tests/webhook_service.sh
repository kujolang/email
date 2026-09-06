#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-webhook-service.XXXXXX")"
fixture_pid=""
service_pid=""
cleanup() {
  local exit_code="$?"
  if [[ -n "${service_pid}" ]] && kill -0 "${service_pid}" 2>/dev/null; then kill "${service_pid}" 2>/dev/null || true; wait "${service_pid}" 2>/dev/null || true; fi
  if [[ -n "${fixture_pid}" ]] && kill -0 "${fixture_pid}" 2>/dev/null; then kill "${fixture_pid}" 2>/dev/null || true; wait "${fixture_pid}" 2>/dev/null || true; fi
  if [[ "${exit_code}" -ne 0 ]]; then
    for safe_name in dispatch-result.json pause-result.json drain-result.json crash-result.json summary.json observations.jsonl; do
      if [[ -f "${fixture_dir}/${safe_name}" ]]; then
        printf '%s\n' "${fixture_dir}/${safe_name}" >&2
        sed -n '1,80p' "${fixture_dir}/${safe_name}" >&2
      fi
    done
    if [[ -f "${fixture_dir}/state/email.db" ]]; then
      sqlite3 -json "${fixture_dir}/state/email.db" 'SELECT service_id,state,processed,consecutive_failures,last_code FROM webhook_service_heartbeats;' >&2 || true
    fi
  fi
  rm -rf "${fixture_dir}"
  return "${exit_code}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_KUJO_BIN="${KUJO_BIN}"
export KUJO_EMAIL_ENTRY_PATH="${repo_dir}/src/main.kujo"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-03T00:00:00Z"
export KUJO_EMAIL_ALLOW_INSECURE_WEBHOOK_FIXTURE=1
export KUJO_EMAIL_ALLOW_WEBHOOK_SERVICE_FIXTURE=1

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
added="$("${repo_dir}/bin/kujo-email" webhook add --name service --url http://127.0.0.1:9/ok --events email.accepted --secret-output-file "${fixture_dir}/webhook.secret" --apply)"
webhook_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["webhook_id"])' <<<"${added}")"

python3 "${repo_dir}/tests/webhook_service_fixture.py" "${fixture_dir}/webhook.secret" "${fixture_dir}/port" "${fixture_dir}/observations.jsonl" "${fixture_dir}/summary.json" "${fixture_dir}/crash-marker" &
fixture_pid="$!"
for _ in $(seq 1 200); do [[ -s "${fixture_dir}/port" ]] && break; kill -0 "${fixture_pid}" 2>/dev/null; sleep 0.025; done
test -s "${fixture_dir}/port"
port="$(<"${fixture_dir}/port")"
sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "UPDATE webhooks SET url='http://127.0.0.1:${port}/ok' WHERE id='${webhook_id}';"
for number in 1 2 3 4; do
  "${repo_dir}/bin/kujo-email" send --from sender@example.com --to "recipient-${number}@example.net" --kind transactional --subject "Concurrent ${number}" --text body --idempotency-key "webhook-service-${number}" >/dev/null
done

disabled="$("${repo_dir}/bin/kujo-email" server webhook-service --max-deliveries 1 --fixture-epoch 100)"
rg -q 'EMAIL_WEBHOOK_SERVICE_DISABLED' <<<"${disabled}"

# Exercise the production default child deadline (30 seconds). Four cold VM
# processes can exceed five seconds before recording their signed responses.
result="$(KUJO_EMAIL_ENABLE_WEBHOOK_SERVICE=1 "${repo_dir}/bin/kujo-email" server webhook-service --name dispatcher --max-deliveries 4 --max-concurrency 4 --max-idle-polls 2 --poll-interval-ms 10 --lease-seconds 5 --fixture-epoch 100)"
printf '%s\n' "${result}" >"${fixture_dir}/dispatch-result.json"
rg -q 'EMAIL_WEBHOOK_SERVICE_COMPLETE' <<<"${result}"
rg -q '"processed": 4' <<<"${result}"
rg -q '"consecutive_failures": 0' <<<"${result}"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(sys.stdin)["data"],json.load(open(sys.argv[1])))' "${repo_dir}/schemas/webhook-service.schema.json" <<<"${result}"
python3 - "${fixture_dir}/observations.jsonl" "${fixture_dir}/summary.json" <<'PY'
import json, pathlib, sys
rows = [json.loads(line) for line in pathlib.Path(sys.argv[1]).read_text().splitlines()]
summary = json.loads(pathlib.Path(sys.argv[2]).read_text())
assert len(rows) == 4, rows
assert len({row["delivery_id"] for row in rows}) == 4
assert all(row["path"] == "/ok" and row["signature_valid"] and row["body_size"] < 2048 for row in rows)
assert summary["maximum_active"] >= 2, summary
PY
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM webhook_deliveries WHERE state='DELIVERED';")" = "4"

pause_plan="$("${repo_dir}/bin/kujo-email" server control pause --service-id webhook:pause --reason maintenance)"
rg -q 'EMAIL_WEBHOOK_SERVICE_CONTROL_PLANNED' <<<"${pause_plan}"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(sys.stdin)["data"],json.load(open(sys.argv[1])))' "${repo_dir}/schemas/webhook-service-control.schema.json" <<<"${pause_plan}"
"${repo_dir}/bin/kujo-email" server control pause --service-id webhook:pause --reason maintenance --apply >/dev/null
KUJO_EMAIL_ENABLE_WEBHOOK_SERVICE=1 "${repo_dir}/bin/kujo-email" server webhook-service --name pause --max-deliveries 1 --max-concurrency 1 --max-idle-polls 1 --poll-interval-ms 10 --lease-seconds 5 --child-timeout-ms 5000 --fixture-epoch 200 >"${fixture_dir}/pause-result.json" &
service_pid="$!"
for _ in $(seq 1 100); do
  state="$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM webhook_service_controls WHERE service_id='webhook:pause';" 2>/dev/null || true)"
  [[ "${state}" == "PAUSED" ]] && break
  sleep 0.02
done
test "${state}" = "PAUSED"
"${repo_dir}/bin/kujo-email" server control resume --service-id webhook:pause --reason maintenance-complete --apply >/dev/null
wait "${service_pid}"
service_pid=""
rg -q 'EMAIL_WEBHOOK_SERVICE_COMPLETE' "${fixture_dir}/pause-result.json"

KUJO_EMAIL_ENABLE_WEBHOOK_SERVICE=1 "${repo_dir}/bin/kujo-email" server webhook-service --name drain --max-deliveries 0 --max-concurrency 1 --max-idle-polls 0 --poll-interval-ms 10 --lease-seconds 5 --child-timeout-ms 5000 --fixture-epoch 300 >"${fixture_dir}/drain-result.json" &
service_pid="$!"
for _ in $(seq 1 1000); do
  heartbeat="$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM webhook_service_heartbeats WHERE service_id='webhook:drain';" 2>/dev/null || true)"
  [[ "${heartbeat}" == "IDLE" ]] && break
  if ! kill -0 "${service_pid}" 2>/dev/null; then break; fi
  sleep 0.02
done
test "${heartbeat}" = "IDLE"
"${repo_dir}/bin/kujo-email" server control drain --service-id webhook:drain --reason fixture-stop --apply >/dev/null
wait "${service_pid}"
service_pid=""
rg -q 'EMAIL_WEBHOOK_SERVICE_DRAINED' "${fixture_dir}/drain-result.json"

sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "UPDATE webhooks SET state='DISABLED' WHERE id='${webhook_id}';"
crash_added="$("${repo_dir}/bin/kujo-email" webhook add --name crash --url "http://127.0.0.1:${port}/crash" --events email.accepted --secret-output-file "${fixture_dir}/crash.secret" --apply)"
crash_hook="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["webhook_id"])' <<<"${crash_added}")"
cp "${fixture_dir}/webhook.secret" "${fixture_dir}/crash.secret"
chmod 600 "${fixture_dir}/crash.secret"
fingerprint="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read().strip()).hexdigest())' "${fixture_dir}/webhook.secret")"
sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "BEGIN; UPDATE webhooks SET fingerprint='${fingerprint}' WHERE id='${crash_hook}'; UPDATE signing_keys SET fingerprint='${fingerprint}' WHERE owner_id='${crash_hook}' AND purpose='webhook' AND state='ACTIVE'; COMMIT;"
"${repo_dir}/bin/kujo-email" send --from sender@example.com --to crash@example.net --kind transactional --subject Crash --text retry --idempotency-key webhook-service-crash >/dev/null
crash_delivery="$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT id FROM webhook_deliveries WHERE webhook_id='${crash_hook}';")"

KUJO_EMAIL_ENABLE_WEBHOOK_SERVICE=1 "${repo_dir}/bin/kujo-email" server webhook-service --name crash --max-deliveries 2 --max-concurrency 1 --max-idle-polls 20 --poll-interval-ms 10 --lease-seconds 5 --child-timeout-ms 60000 --max-consecutive-failures 3 --fixture-epoch 400 >"${fixture_dir}/crash-result.json" &
service_pid="$!"
for _ in $(seq 1 1000); do [[ -s "${fixture_dir}/crash-marker" ]] && break; kill -0 "${service_pid}" 2>/dev/null; sleep 0.02; done
test -s "${fixture_dir}/crash-marker"
child_pid="$(pgrep -P "${service_pid}" | head -n 1 || true)"
test -n "${child_pid}"
kill "${child_pid}"
wait "${service_pid}"
service_pid=""
rg -q 'EMAIL_WEBHOOK_SERVICE_COMPLETE' "${fixture_dir}/crash-result.json"
rg -q '"processed": 2' "${fixture_dir}/crash-result.json"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state || ':' || attempt FROM webhook_deliveries WHERE id='${crash_delivery}';")" = "DELIVERED:1"
python3 - "${fixture_dir}/observations.jsonl" "${crash_delivery}" <<'PY'
import json, pathlib, sys
rows = [row for row in map(json.loads, pathlib.Path(sys.argv[1]).read_text().splitlines()) if row["delivery_id"] == sys.argv[2]]
assert len(rows) == 2, rows
assert [row["crash_number"] for row in rows] == [1, 2]
assert all(row["signature_valid"] for row in rows)
PY
status="$("${repo_dir}/bin/kujo-email" server control status --service-id webhook:crash)"
rg -q '"state": "STOPPED"' <<<"${status}"
rg -q '"processed": 2' <<<"${status}"
if rg -q "$(<"${fixture_dir}/webhook.secret")" "${fixture_dir}/crash-result.json"; then exit 1; fi

printf 'webhook service tests: 30 passed\n'
