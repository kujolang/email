#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
probe_server_pid=""
cleanup() {
    if [[ -n "${probe_server_pid}" ]]; then kill "${probe_server_pid}" 2>/dev/null || true; fi
    rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
if [[ "${KUJO_BIN}" == */* ]]; then
    KUJO_BIN="$(cd "$(dirname "${KUJO_BIN}")" && pwd)/$(basename "${KUJO_BIN}")"
    export KUJO_BIN
fi
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-01T00:00:00Z"

private_key="${fixture_dir}/probe-private.pem"
public_key="${fixture_dir}/probe-public.pem"
openssl genpkey -quiet -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "${private_key}"
openssl pkey -in "${private_key}" -pubout -out "${public_key}" >/dev/null 2>&1
chmod 600 "${private_key}"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null

key_plan="$("${repo_dir}/bin/kujo-email" host relay-key-add --probe-id external-probe-1 --public-key-file "${public_key}")"
rg -q 'host.relay-key-add.plan' <<<"${key_plan}"
rg -q '"applied": false' <<<"${key_plan}"
missing_key="$("${repo_dir}/bin/kujo-email" host relay-challenge --domain example.com --probe-id external-probe-1 --idempotency-key first --now-epoch 1000 --apply)"
rg -q 'EMAIL_OPEN_RELAY_PROBE_KEY_NOT_ACTIVE' <<<"${missing_key}"

key_apply="$("${repo_dir}/bin/kujo-email" host relay-key-add --probe-id external-probe-1 --public-key-file "${public_key}" --apply)"
rg -q '"applied": true' <<<"${key_apply}"
if rg -q 'PRIVATE KEY' <<<"${key_apply}"; then exit 1; fi
key_replay="$("${repo_dir}/bin/kujo-email" host relay-key-add --probe-id external-probe-1 --public-key-file "${public_key}" --apply)"
rg -q '"idempotent_replay": true' <<<"${key_replay}"
wrong_port="$("${repo_dir}/bin/kujo-email" host relay-challenge --domain example.com --probe-id external-probe-1 --idempotency-key wrong-port --now-epoch 1000 --port 587 --apply)"
rg -q 'EMAIL_OPEN_RELAY_CHALLENGE_INPUT_INVALID' <<<"${wrong_port}"

challenge_plan="$("${repo_dir}/bin/kujo-email" host relay-challenge --domain example.com --probe-id external-probe-1 --idempotency-key first --now-epoch 1000)"
rg -q 'host.relay-challenge.plan' <<<"${challenge_plan}"
rg -q '"data_permitted": false' <<<"${challenge_plan}"
challenge_file="${fixture_dir}/challenge.json"
"${repo_dir}/bin/kujo-email" host relay-challenge --domain example.com --probe-id external-probe-1 --idempotency-key first --now-epoch 1000 --apply >"${challenge_file}"
rg -q '"state": "ISSUED"' "${challenge_file}"

receipt_file="${fixture_dir}/receipt.json"
KUJO_EMAIL_RELAY_CHALLENGE_FILE="${challenge_file}" \
KUJO_EMAIL_RELAY_PRIVATE_KEY_FILE="${private_key}" \
KUJO_EMAIL_RELAY_PROBE_ID="external-probe-1" \
KUJO_EMAIL_RELAY_OBSERVED_AT=1100 \
KUJO_EMAIL_RELAY_VALID_UNTIL=85000 \
"${KUJO_BIN}" run "${repo_dir}/tests/open_relay_sign_fixture.kujo" >"${receipt_file}"

verify_plan="$("${repo_dir}/bin/kujo-email" host relay-verify --domain example.com --receipt-file "${receipt_file}" --now-epoch 1200)"
rg -q 'host.relay-verify.plan' <<<"${verify_plan}"
rg -q '"production_promotable": true' <<<"${verify_plan}"
status_before="$("${repo_dir}/bin/kujo-email" host relay-status --domain example.com --now-epoch 1200)"
rg -q '"safe": false' <<<"${status_before}"

verified="$("${repo_dir}/bin/kujo-email" host relay-verify --domain example.com --receipt-file "${receipt_file}" --now-epoch 1200 --apply)"
rg -q 'EMAIL_OPEN_RELAY_NEGATIVE_TEST_PASSED' <<<"${verified}"
rg -q '"applied": true' <<<"${verified}"
if rg -q 'PRIVATE KEY|nonce' <<<"${verified}"; then exit 1; fi

status="$("${repo_dir}/bin/kujo-email" host relay-status --domain example.com --now-epoch 1200)"
rg -q '"safe": true' <<<"${status}"
rg -q '"receipt_count": 1' <<<"${status}"
doctor="$(cd "${repo_dir}" && KUJO_EMAIL_DOCTOR_NOW_EPOCH=1200 "${KUJO_BIN}" doctor email --json || true)"
rg -q 'DOCTOR_OPEN_RELAY_NEGATIVE_TEST_PASSED' <<<"${doctor}"

replay="$("${repo_dir}/bin/kujo-email" host relay-verify --domain example.com --receipt-file "${receipt_file}" --now-epoch 1200 --apply)"
rg -q '"idempotent_replay": true' <<<"${replay}"
expired="$("${repo_dir}/bin/kujo-email" host relay-status --domain example.com --now-epoch 85001)"
rg -q 'EMAIL_OPEN_RELAY_EVIDENCE_EXPIRED' <<<"${expired}"
rg -q '"safe": false' <<<"${expired}"
expired_doctor="$(cd "${repo_dir}" && KUJO_EMAIL_DOCTOR_NOW_EPOCH=85001 "${KUJO_BIN}" doctor email --json || true)"
rg -q 'DOCTOR_OPEN_RELAY_EVIDENCE_EXPIRED' <<<"${expired_doctor}"
rg -q '"production_send_enabled": false' <<<"${expired_doctor}"

relay_credentials="${fixture_dir}/relay-credentials.json"
printf '%s\n' '{"username":"fixture","password":"fixture"}' >"${relay_credentials}"
chmod 600 "${relay_credentials}"
"${repo_dir}/bin/kujo-email" relay add --name live-gate --host relay.example.net --credential-file "${relay_credentials}" --apply >/dev/null
python3 - "${KUJO_EMAIL_STATE_DIR}/email.db" <<'PY'
import sqlite3
import sys

db = sqlite3.connect(sys.argv[1])
db.execute("UPDATE domains SET dns_verified=1,dkim_verified=1 WHERE domain='example.com'")
db.execute("INSERT INTO messages (id,tenant_id,idempotency_key,kind,sender,recipient,subject,text_body,state,provider,created_at) VALUES (?,?,?,?,?,?,?,?,?,?,?)", ("em_live_gate", "default", "live-gate", "transactional", "sender@example.com", "recipient@example.net", "gate", "gate", "SENDING", "generic", "2026-09-01T00:00:00Z"))
db.execute("INSERT INTO queue (message_id,state,attempt,lease_owner,lease_until,next_attempt_at) VALUES (?,?,?,?,?,?)", ("em_live_gate", "SENDING", 0, "live-gate-worker", 90000, 0))
db.commit()
PY
live_denied="$(KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 "${repo_dir}/bin/kujo-email" queue deliver-relay --message-id em_live_gate --worker live-gate-worker --relay live-gate --now-epoch 85001 --apply)"
rg -q 'EMAIL_PRODUCTION_READINESS_REQUIRED' <<<"${live_denied}"
rg -q 'fresh_external_open_relay_receipt' <<<"${live_denied}"
rg -q '"network_attempted": false' <<<"${live_denied}"

conflict_receipt="${fixture_dir}/conflict.json"
KUJO_EMAIL_RELAY_CHALLENGE_FILE="${challenge_file}" \
KUJO_EMAIL_RELAY_PRIVATE_KEY_FILE="${private_key}" \
KUJO_EMAIL_RELAY_PROBE_ID="external-probe-1" \
KUJO_EMAIL_RELAY_OBSERVED_AT=1101 \
KUJO_EMAIL_RELAY_VALID_UNTIL=85000 \
"${KUJO_BIN}" run "${repo_dir}/tests/open_relay_sign_fixture.kujo" >"${conflict_receipt}"
conflict="$("${repo_dir}/bin/kujo-email" host relay-verify --domain example.com --receipt-file "${conflict_receipt}" --now-epoch 1200 --apply)"
rg -q 'EMAIL_OPEN_RELAY_RECEIPT_CONFLICT' <<<"${conflict}"

second_challenge="${fixture_dir}/challenge-accepted.json"
"${repo_dir}/bin/kujo-email" host relay-challenge --domain example.com --probe-id external-probe-1 --idempotency-key accepted --now-epoch 2000 --apply >"${second_challenge}"
accepted_receipt="${fixture_dir}/accepted.json"
KUJO_EMAIL_RELAY_CHALLENGE_FILE="${second_challenge}" \
KUJO_EMAIL_RELAY_PRIVATE_KEY_FILE="${private_key}" \
KUJO_EMAIL_RELAY_PROBE_ID="external-probe-1" \
KUJO_EMAIL_RELAY_SOURCE_IP="8.8.4.4" \
KUJO_EMAIL_RELAY_OBSERVED_AT=2100 \
KUJO_EMAIL_RELAY_VALID_UNTIL=86000 \
KUJO_EMAIL_RELAY_ACCEPT_INDEX=0 \
"${KUJO_BIN}" run "${repo_dir}/tests/open_relay_sign_fixture.kujo" >"${accepted_receipt}"
accepted="$("${repo_dir}/bin/kujo-email" host relay-verify --domain example.com --receipt-file "${accepted_receipt}" --now-epoch 2200 --apply)"
rg -q 'EMAIL_OPEN_RELAY_SCENARIO_NOT_DENIED' <<<"${accepted}"

third_challenge="${fixture_dir}/challenge-local.json"
"${repo_dir}/bin/kujo-email" host relay-challenge --domain example.com --probe-id external-probe-1 --idempotency-key local --now-epoch 3000 --apply >"${third_challenge}"
local_receipt="${fixture_dir}/local.json"
KUJO_EMAIL_RELAY_CHALLENGE_FILE="${third_challenge}" \
KUJO_EMAIL_RELAY_PRIVATE_KEY_FILE="${private_key}" \
KUJO_EMAIL_RELAY_PROBE_ID="external-probe-1" \
KUJO_EMAIL_RELAY_SOURCE_IP="127.0.0.1" \
KUJO_EMAIL_RELAY_OBSERVED_AT=3100 \
KUJO_EMAIL_RELAY_VALID_UNTIL=87000 \
"${KUJO_BIN}" run "${repo_dir}/tests/open_relay_sign_fixture.kujo" >"${local_receipt}"
local="$("${repo_dir}/bin/kujo-email" host relay-verify --domain example.com --receipt-file "${local_receipt}" --now-epoch 3200 --apply)"
rg -q 'EMAIL_OPEN_RELAY_EXTERNAL_SOURCE_REQUIRED' <<<"${local}"

cross_tenant="$("${repo_dir}/bin/kujo-email" host relay-verify --tenant other --domain example.com --receipt-file "${receipt_file}" --now-epoch 1200 --apply)"
rg -q 'EMAIL_OPEN_RELAY_CHALLENGE_UNKNOWN' <<<"${cross_tenant}"

evidence_file="$(find "${KUJO_EMAIL_STATE_DIR}/evidence/open-relay" -type f -name '*.json')"
test -n "${evidence_file}"
test "$(stat -f '%Lp' "${evidence_file}" 2>/dev/null || stat -c '%a' "${evidence_file}")" = "600"

probe_port_file="${fixture_dir}/probe-port"
probe_data_log="${fixture_dir}/probe-data.log"
python3 -u "${repo_dir}/tests/open_relay_probe_server.py" "${probe_data_log}" >"${probe_port_file}" 2>"${fixture_dir}/probe-server.err" &
probe_server_pid=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s "${probe_port_file}" ]] && break; sleep 0.1; done
probe_port="$(head -1 "${probe_port_file}")"
probe_challenge="${fixture_dir}/probe-challenge.json"
KUJO_EMAIL_RELAY_FIXTURE_PORT="${probe_port}" "${KUJO_BIN}" run "${repo_dir}/tests/open_relay_challenge_fixture.kujo" >"${probe_challenge}"
probe_receipt="${fixture_dir}/probe-receipt.json"
KUJO_EMAIL_RELAY_CHALLENGE_FILE="${probe_challenge}" \
KUJO_EMAIL_RELAY_PRIVATE_KEY_FILE="${private_key}" \
KUJO_EMAIL_RELAY_PROBE_ID="external-probe-1" \
KUJO_EMAIL_RELAY_SOURCE_IP="8.8.8.8" \
KUJO_EMAIL_RELAY_OBSERVED_AT=1100 \
KUJO_EMAIL_RELAY_VALID_UNTIL=85000 \
"${KUJO_BIN}" run "${repo_dir}/tools/open_relay_probe.kujo" >"${probe_receipt}"
KUJO_EMAIL_RELAY_CHALLENGE_FILE="${probe_challenge}" \
KUJO_EMAIL_RELAY_RECEIPT_FILE="${probe_receipt}" \
KUJO_EMAIL_RELAY_PUBLIC_KEY_FILE="${public_key}" \
"${KUJO_BIN}" run "${repo_dir}/tests/open_relay_probe_result_test.kujo" | rg -q '3 passed'
test ! -s "${probe_data_log}"
kill "${probe_server_pid}" 2>/dev/null || true
wait "${probe_server_pid}" 2>/dev/null || true
probe_server_pid=""

key_list="$("${repo_dir}/bin/kujo-email" host relay-key-list)"
rg -q '"public_key_material_included": false' <<<"${key_list}"
if rg -q 'BEGIN PUBLIC KEY' <<<"${key_list}"; then exit 1; fi
revoke_plan="$("${repo_dir}/bin/kujo-email" host relay-key-revoke --probe-id external-probe-1 --audit-reason rotated)"
rg -q 'host.relay-key-revoke.plan' <<<"${revoke_plan}"
rg -q '"readiness_invalidated": true' <<<"${revoke_plan}"
still_safe="$("${repo_dir}/bin/kujo-email" host relay-status --domain example.com --now-epoch 1200)"
rg -q '"safe": true' <<<"${still_safe}"
revoked="$("${repo_dir}/bin/kujo-email" host relay-key-revoke --probe-id external-probe-1 --audit-reason rotated --apply)"
rg -q '"applied": true' <<<"${revoked}"
revoked_status="$("${repo_dir}/bin/kujo-email" host relay-status --domain example.com --now-epoch 1200)"
rg -q '"safe": false' <<<"${revoked_status}"
revoked_challenge="$("${repo_dir}/bin/kujo-email" host relay-challenge --domain example.com --probe-id external-probe-1 --idempotency-key after-revoke --now-epoch 4000 --apply)"
rg -q 'EMAIL_OPEN_RELAY_PROBE_KEY_NOT_ACTIVE' <<<"${revoked_challenge}"

echo "open relay readiness integration tests: 44 passed"
