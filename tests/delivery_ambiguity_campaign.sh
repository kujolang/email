#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
fixture_pid=""
worker_pid=""

cleanup() {
  if [[ -n "${worker_pid}" ]] && kill -0 "${worker_pid}" 2>/dev/null; then kill "${worker_pid}" 2>/dev/null || true; fi
  if [[ -n "${fixture_pid}" ]] && kill -0 "${fixture_pid}" 2>/dev/null; then kill "${fixture_pid}" 2>/dev/null || true; fi
  wait "${worker_pid}" 2>/dev/null || true
  wait "${fixture_pid}" 2>/dev/null || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT
source "${repo_dir}/tests/smtp_crash_helpers.sh"

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_NOW="2026-09-05T00:00:00Z"
export KUJO_EMAIL_WIRE_DATE="Sat, 05 Sep 2026 00:00:00 +0000"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

run_case() {
  local mode="$1"
  local epoch="$2"
  local state_dir="${fixture_dir}/${mode}-state"
  local marker="${fixture_dir}/${mode}-message-data.json"
  local port_file="${fixture_dir}/${mode}-port"
  local transcript="${fixture_dir}/${mode}-transcript.json"
  export KUJO_EMAIL_STATE_DIR="${state_dir}"

  "${repo_dir}/bin/kujo-email" init example.com >/dev/null
  local key_result
  key_result="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
  local dkim_record
  dkim_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${key_result}")"
  KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" key verify \
    --domain example.com --selector k1 --fixture-record "${dkim_record}" >/dev/null
  "${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null

  if [[ "${mode}" == "direct" ]]; then
    "${repo_dir}/bin/kujo-email" ip-pool create --name ambiguity-direct \
      --ip 127.0.0.1 --domain example.com --kind transactional \
      --criticality normal --priority 1 --apply >/dev/null
    "${repo_dir}/bin/kujo-email" ip-pool verify --pool ambiguity-direct --apply >/dev/null
  fi

  local send_result
  send_result="$("${repo_dir}/bin/kujo-email" send --from billing@example.com \
    --to recipient@example.net --kind transactional --subject "Ambiguous ${mode}" \
    --text 'must not be replayed blindly' --idempotency-key "ambiguity-${mode}-1")"
  local message_id
  message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${send_result}")"
  local worker="ambiguity-${mode}-worker"
  "${repo_dir}/bin/kujo-email" queue lease --worker "${worker}" \
    --now-epoch "${epoch}" --lease-seconds 5 >/dev/null

  local connected="${fixture_dir}/${mode}-connected"
  # Keep the argument array nonempty: Bash 3.2 treats an empty array expansion
  # as unset under nounset, before the direct-delivery fixture can start.
  local fixture_args=(
    --port-file "${port_file}" --cert "${fixture_dir}/cert.pem"
    --key "${fixture_dir}/key.pem" --transcript "${transcript}"
    --connection-established "${connected}"
    --hang-before-message-response "${marker}" --hang-seconds 300
  )
  if [[ "${mode}" == "relay" ]]; then
    fixture_args+=(--auth-username ambiguity-user --auth-password ambiguity-password)
  fi
  python3 "${repo_dir}/tests/smtp_fixture.py" "${fixture_args[@]}" \
    >"${fixture_dir}/${mode}-fixture.out" 2>"${fixture_dir}/${mode}-fixture.err" &
  fixture_pid="$!"
  for _ in $(seq 1 400); do [[ -s "${port_file}" ]] && break; sleep 0.025; done
  test -s "${port_file}"
  local port
  port="$(<"${port_file}")"
  if [[ "${mode}" == "relay" ]]; then
    local credential="${fixture_dir}/relay-credential.json"
    printf '%s\n' '{"username":"ambiguity-user","password":"ambiguity-password"}' >"${credential}"
    chmod 600 "${credential}"
    "${repo_dir}/bin/kujo-email" relay add --name ambiguity-relay \
      --host 127.0.0.1 --port "${port}" --server-name localhost \
      --credential-file "${credential}" --apply >/dev/null
  fi

  if [[ "${mode}" == "direct" ]]; then
    KUJO_EMAIL_ALLOW_DIRECT_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" \
      queue deliver-direct --message-id "${message_id}" --worker "${worker}" \
      --now-epoch "${epoch}" --mx-host 127.0.0.1 --mx-port "${port}" \
      --server-name localhost --ca-pem-path "${fixture_dir}/cert.pem" --apply \
      >"${fixture_dir}/${mode}-worker.out" 2>"${fixture_dir}/${mode}-worker.err" &
  else
    KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" \
      queue deliver-relay --message-id "${message_id}" --worker "${worker}" \
      --now-epoch "${epoch}" --relay ambiguity-relay \
      --ca-pem-path "${fixture_dir}/cert.pem" --apply \
      >"${fixture_dir}/${mode}-worker.out" 2>"${fixture_dir}/${mode}-worker.err" &
  fi
  worker_pid="$!"
  wait_for_connection "${connected}" "${fixture_dir}/${mode}-worker"

  for _ in $(seq 1 1200); do
    [[ -s "${marker}" ]] && break
    kill -0 "${worker_pid}" 2>/dev/null || break
    sleep 0.025
  done
  if [[ ! -s "${marker}" ]]; then
    echo "${mode} worker did not reach the post-DATA crash boundary" >&2
    cat "${fixture_dir}/${mode}-worker.out" "${fixture_dir}/${mode}-worker.err" >&2
    exit 1
  fi
  python3 - "${marker}" <<'PY'
import json
import sys
marker = json.load(open(sys.argv[1], encoding="utf-8"))
assert marker["stage"] == "MESSAGE_DATA"
assert len(marker["wire_sha256"]) == 64
assert marker["wire_bytes"] > 0
assert "subject" not in marker and "body" not in marker
PY

  kill -9 "${worker_pid}"
  wait "${worker_pid}" 2>/dev/null || true
  worker_pid=""
  kill "${fixture_pid}" 2>/dev/null || true
  wait "${fixture_pid}" 2>/dev/null || true
  fixture_pid=""

  local recovered
  recovered="$("${repo_dir}/bin/kujo-email" queue recover --now-epoch "$((epoch + 5))")"
  rg -q '"recovered": 1' <<<"${recovered}"
  local trace
  trace="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
  rg -q '"state": "QUARANTINED"' <<<"${trace}"
  rg -q 'EMAIL_DELIVERY_EXECUTION_INTERRUPTED' <<<"${trace}"
  rg -q '"state": "INTERRUPTED"' <<<"${trace}"
  test "$(sqlite3 "${state_dir}/email.db" "SELECT COUNT(*) FROM delivery_executions WHERE message_id='${message_id}' AND state='INTERRUPTED';")" = "1"
  test "$(sqlite3 "${state_dir}/email.db" "SELECT COUNT(*) FROM message_attempts WHERE message_id='${message_id}';")" = "0"
  if rg -q 'ambiguity-password|must not be replayed blindly' \
    "${fixture_dir}/${mode}-worker.out" "${fixture_dir}/${mode}-worker.err"; then
    exit 1
  fi
}

run_case relay 100
run_case direct 200

echo "post-DATA ambiguous delivery process-kill tests: 24 passed"
