#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
state_dir="$(mktemp -d)"
trap 'rm -rf "${state_dir}"' EXIT
export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
if [[ "${KUJO_BIN}" == */* ]]; then
  KUJO_BIN="$(cd "$(dirname "${KUJO_BIN}")" && pwd)/$(basename "${KUJO_BIN}")"
  export KUJO_BIN
fi
export KUJO_EMAIL_STATE_DIR="${state_dir}"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1

init_out="$("${repo_dir}/bin/kujo-email" init example.com)"
rg -q '"readiness": "DNS_PENDING"' <<<"${init_out}"

orphan_before=0
if [[ -d "${state_dir}/message-blobs" ]]; then
  orphan_before="$(find "${state_dir}/message-blobs" -type f | wc -l | tr -d ' ')"
fi
failed_bulk="$("${repo_dir}/bin/kujo-email" send --from news@example.com --to consented@example.net --kind marketing --subject News --text 'News body' --consent --idempotency-key failed-bulk-1)"
rg -q 'EMAIL_UNSUBSCRIBE_MANAGED_KEY_REQUIRED' <<<"${failed_bulk}"
orphan_after=0
if [[ -d "${state_dir}/message-blobs" ]]; then
  orphan_after="$(find "${state_dir}/message-blobs" -type f | wc -l | tr -d ' ')"
fi
test "${orphan_after}" = "${orphan_before}"
test "$(sqlite3 "${state_dir}/email.db" "SELECT COUNT(*) FROM message_submissions WHERE idempotency_key='failed-bulk-1';")" = "0"

reputation_plan="$("${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --attempted 1000 --accepted 990 --deferred 5 --hard-bounces 5 --complaints 0 --auth-failures 0 --prior-baseline-attempted 900 --healthy-windows 3 --signal-freshness 2026-08-31T00:00:00Z)"
rg -q 'reputation.evaluate.plan' <<<"${reputation_plan}"
rg -q 'REPUTATION_WARMUP_REQUIRED' <<<"${reputation_plan}"
reputation_apply="$("${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --attempted 1000 --accepted 990 --deferred 5 --hard-bounces 5 --complaints 0 --auth-failures 0 --prior-baseline-attempted 900 --healthy-windows 3 --signal-freshness 2026-08-31T00:00:00Z --apply)"
rg -q '"state": "WARMING"' <<<"${reputation_apply}"
rg -q '"applied": true' <<<"${reputation_apply}"
reputation_throttle="$("${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --attempted 1000 --accepted 750 --deferred 200 --hard-bounces 0 --complaints 0 --auth-failures 0 --prior-baseline-attempted 1000 --healthy-windows 0 --apply)"
rg -q '"state": "THROTTLED"' <<<"${reputation_throttle}"
rg -q 'REPUTATION_DEFERRAL_SPIKE' <<<"${reputation_throttle}"
reputation_list="$("${repo_dir}/bin/kujo-email" reputation)"
rg -q '"reason_codes": true' <<<"${reputation_list}"
rg -q '"manual_release_required": 0' <<<"${reputation_list}"

warmup_plan="$("${repo_dir}/bin/kujo-email" warmup evaluate --domain example.com --healthy-windows 2 --policy-ceiling 1000)"
rg -q 'warmup.evaluate.plan' <<<"${warmup_plan}"
rg -q '"ceiling_per_hour": 10' <<<"${warmup_plan}"
warmup_apply="$("${repo_dir}/bin/kujo-email" warmup evaluate --domain example.com --healthy-windows 2 --policy-ceiling 1000 --apply)"
rg -q '"ceiling_per_hour": 10' <<<"${warmup_apply}"
warmup_status="$("${repo_dir}/bin/kujo-email" warmup status)"
rg -q '"state": "WARMING"' <<<"${warmup_status}"

pool_invalid="$("${repo_dir}/bin/kujo-email" ip-pool create --name bad --ip 999.0.2.10)"
rg -q 'IP_POOL_ADDRESS_INVALID' <<<"${pool_invalid}"
pool_plan="$("${repo_dir}/bin/kujo-email" ip-pool create --name critical --ip 192.0.2.10 --domain example.com --kind critical_transactional --criticality critical --priority 10)"
rg -q 'ip-pool.create.plan' <<<"${pool_plan}"
rg -q '"mutation_required": true' <<<"${pool_plan}"
pool_apply="$("${repo_dir}/bin/kujo-email" ip-pool create --name critical --ip 192.0.2.10 --domain example.com --kind critical_transactional --criticality critical --priority 10 --apply)"
rg -q '"applied": true' <<<"${pool_apply}"
pool_id="$(sed -n 's/.*"pool_id": "\([^"]*\)".*/\1/p' <<<"${pool_apply}")"
test -n "${pool_id}"
pool_replay="$("${repo_dir}/bin/kujo-email" ip-pool create --name critical --ip 192.0.2.10 --domain example.com --kind critical_transactional --criticality critical --priority 10 --apply)"
rg -q '"idempotent_replay": true' <<<"${pool_replay}"
pool_conflict="$("${repo_dir}/bin/kujo-email" ip-pool create --name critical --ip 192.0.2.11 --domain example.com --kind critical_transactional --criticality critical --priority 10 --apply)"
rg -q 'EMAIL_IP_POOL_CONFLICT' <<<"${pool_conflict}"
pool_inspect="$("${repo_dir}/bin/kujo-email" ip-pool inspect --pool "${pool_id}")"
rg -q '192.0.2.10' <<<"${pool_inspect}"
pool_assign_plan="$("${repo_dir}/bin/kujo-email" ip-pool assign --pool critical --kind transactional --criticality normal)"
rg -q 'ip-pool.assign.plan' <<<"${pool_assign_plan}"
rg -q '"kind": "transactional"' <<<"${pool_assign_plan}"
pool_assign="$("${repo_dir}/bin/kujo-email" ip-pool assign --pool critical --kind transactional --criticality normal --apply)"
rg -q 'IP_POOL_ASSIGNMENT_CHANGED' "${state_dir}/email.db" 2>/dev/null || rg -q '"applied": true' <<<"${pool_assign}"
pool_list="$("${repo_dir}/bin/kujo-email" ip-pool list)"
rg -q '"message_kind": "transactional"' <<<"${pool_list}"
rg -q '192.0.2.10' <<<"${pool_list}"
pool_verify_unavailable="$("${repo_dir}/bin/kujo-email" ip-pool verify --pool critical)"
rg -q 'EMAIL_IP_POOL_BIND_VERIFICATION_FAILED' <<<"${pool_verify_unavailable}"
local_pool="$("${repo_dir}/bin/kujo-email" ip-pool create --name local-verification --ip 127.0.0.1 --domain example.com --apply)"
rg -q '"applied": true' <<<"${local_pool}"
pool_verify_plan="$("${repo_dir}/bin/kujo-email" ip-pool verify --pool local-verification)"
rg -q 'ip-pool.verify.plan' <<<"${pool_verify_plan}"
rg -q '"scope": "loopback"' <<<"${pool_verify_plan}"
rg -q '"publicly_routable": false' <<<"${pool_verify_plan}"
pool_verify="$("${repo_dir}/bin/kujo-email" ip-pool verify --pool local-verification --apply)"
rg -q '"bind_verified": true' <<<"${pool_verify}"
rg -q 'evidence:ip-pool-bind:' <<<"${pool_verify}"
pool_verify_inspect="$("${repo_dir}/bin/kujo-email" ip-pool inspect --pool local-verification)"
rg -q '"bind_verified": 1' <<<"${pool_verify_inspect}"
rg -q '"publicly_routable": 0' <<<"${pool_verify_inspect}"

credential_plan="$("${repo_dir}/bin/kujo-email" credential create --name integration-agent --scopes email:send:transactional,email:message:read-own --secret-output-file "${state_dir}/agent.secret")"
rg -q 'credential.create.plan' <<<"${credential_plan}"
test ! -e "${state_dir}/agent.secret"
credential_out="$("${repo_dir}/bin/kujo-email" credential create --name integration-agent --scopes email:send:transactional,email:message:read-own --secret-output-file "${state_dir}/agent.secret" --apply)"
rg -q '"secret_material_included": false' <<<"${credential_out}"
if rg -q 'em_cred_[a-z0-9]*\.[a-z0-9]' <<<"${credential_out}"; then exit 1; fi
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${state_dir}/agent.secret")" = "600"
credential_id="$(sed -n 's/.*"credential_id": "\([^"]*\)".*/\1/p' <<<"${credential_out}")"
credential_list="$("${repo_dir}/bin/kujo-email" credential list)"
rg -q "${credential_id}" <<<"${credential_list}"
revoke_denied="$("${repo_dir}/bin/kujo-email" credential revoke --id "${credential_id}" --apply)"
rg -q 'EMAIL_CREDENTIAL_REVOKE_REASON_REQUIRED' <<<"${revoke_denied}"
revoke_plan="$("${repo_dir}/bin/kujo-email" credential revoke --id "${credential_id}" --audit-reason integration-complete)"
rg -q 'credential.revoke.plan' <<<"${revoke_plan}"
revoke_out="$("${repo_dir}/bin/kujo-email" credential revoke --id "${credential_id}" --audit-reason integration-complete --apply)"
rg -q '"revoked": true' <<<"${revoke_out}"

key_out="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
rg -q '"state": "NEXT"' <<<"${key_out}"
rg -q '"private_material_included": false' <<<"${key_out}"
rg -q 'v=DKIM1; k=rsa; p=' <<<"${key_out}"
if rg -q 'PRIVATE KEY' <<<"${key_out}"; then exit 1; fi
key_replay="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
rg -q '"idempotent_replay": true' <<<"${key_replay}"
private_key_file="$(find "${state_dir}/keys" -type f -name '*.pem' -print -quit)"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${private_key_file}")" = "600"
activate_out="$("${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1)"
rg -q 'EMAIL_DKIM_KEY_NOT_VERIFIED' <<<"${activate_out}"
key_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${key_out}")"
verified_out="$("${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${key_record}")"
rg -q '"state": "PUBLISHED"' <<<"${verified_out}"
active_out="$("${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1)"
rg -q '"state": "ACTIVE"' <<<"${active_out}"

key2_out="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k2)"
key2_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${key2_out}")"
"${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k2 --fixture-record "${key2_record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k2 >/dev/null
key_list="$("${repo_dir}/bin/kujo-email" key list)"
rg -q '"state": "GRACE"' <<<"${key_list}"
rg -q '"state": "ACTIVE"' <<<"${key_list}"
retire_out="$("${repo_dir}/bin/kujo-email" key retire --domain example.com --selector k1 --audit-reason rotation-complete)"
rg -q '"state": "RETIRED"' <<<"${retire_out}"
rg -q '"audit_reason_recorded": true' <<<"${retire_out}"

doctor_out="$(cd "${repo_dir}" && KUJO_EMAIL_DOCTOR_NOW_EPOCH=100 "${KUJO_BIN}" doctor email --deep --json || true)"
rg -q '"readiness": "SECURITY_FAILED"' <<<"${doctor_out}"
rg -q '"production_send_enabled": false' <<<"${doctor_out}"

send_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Receipt --text 'Receipt body' --idempotency-key order-123)"
message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${send_out}")"
test -n "${message_id}"
rg -q "${pool_id}" <<<"${send_out}"
test "$(sqlite3 "${state_dir}/email.db" "SELECT length(request_hash) FROM message_submissions WHERE id='${message_id}';")" = "64"
test "$(sqlite3 "${state_dir}/email.db" "SELECT name FROM schema_migrations WHERE version=28;")" = "submission-idempotency-payload-binding"

replay_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Receipt --text 'Receipt body' --idempotency-key order-123)"
rg -q '"idempotent_replay": true' <<<"${replay_out}"
conflict_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Changed --text 'Different payload' --idempotency-key order-123)"
rg -q 'EMAIL_IDEMPOTENCY_CONFLICT' <<<"${conflict_out}"
rg -q '"idempotent_replay": false' <<<"${conflict_out}"

cancel_send="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to cancel@example.net --kind transactional --subject Cancel --text 'Cancel body' --idempotency-key cancel-1)"
cancel_message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${cancel_send}")"
test -n "${cancel_message_id}"
cancel_plan="$("${repo_dir}/bin/kujo-email" queue cancel --message-id "${cancel_message_id}" --reason requested)"
rg -q 'dev.kujolang.email.queue-cancel-plan.v1' <<<"${cancel_plan}"
rg -q '"mutation_required": true' <<<"${cancel_plan}"
test "$(sqlite3 "${state_dir}/email.db" "SELECT state FROM queue WHERE message_id='${cancel_message_id}';")" = "QUEUED"
cancel_apply="$("${repo_dir}/bin/kujo-email" queue cancel --message-id "${cancel_message_id}" --reason requested --apply)"
rg -q '"state": "CANCELLED"' <<<"${cancel_apply}"
rg -q '"mutation_applied": true' <<<"${cancel_apply}"
test "$(sqlite3 "${state_dir}/email.db" "SELECT q.state || ':' || m.state FROM queue q JOIN messages m ON m.id=q.message_id WHERE q.message_id='${cancel_message_id}';")" = "CANCELLED:CANCELLED"
cancel_replay="$("${repo_dir}/bin/kujo-email" queue cancel --message-id "${cancel_message_id}" --reason requested --apply)"
rg -q '"idempotent_replay": true' <<<"${cancel_replay}"

lease_out="$("${repo_dir}/bin/kujo-email" queue lease --worker worker-a --now-epoch 100 --lease-seconds 60)"
rg -q '"leased": true' <<<"${lease_out}"
rg -q "${message_id}" <<<"${lease_out}"

invalid_result="$("${repo_dir}/bin/kujo-email" queue apply-result --message-id "${message_id}" --worker worker-a --status-code 354 --now-epoch 100)"
rg -q 'EMAIL_SMTP_RESULT_INVALID' <<<"${invalid_result}"
test "$(sqlite3 "${state_dir}/email.db" "SELECT state FROM queue WHERE message_id='${message_id}';")" = "SENDING"
test "$(sqlite3 "${state_dir}/email.db" "SELECT COUNT(*) FROM message_attempts WHERE message_id='${message_id}';")" = "0"
defer_out="$("${repo_dir}/bin/kujo-email" queue apply-result --message-id "${message_id}" --worker worker-a --status-code 451 --enhanced-code 4.7.28 --now-epoch 100)"
rg -q '"state": "DEFERRED"' <<<"${defer_out}"
next_attempt_at="$(sed -n 's/.*"next_attempt_at": \([0-9][0-9]*\).*/\1/p' <<<"${defer_out}")"
test -n "${next_attempt_at}"

early_lease="$("${repo_dir}/bin/kujo-email" queue lease --worker worker-a --now-epoch 100 --lease-seconds 60)"
rg -q '"leased": false' <<<"${early_lease}"

retry_lease="$("${repo_dir}/bin/kujo-email" queue lease --worker worker-a --now-epoch "${next_attempt_at}" --lease-seconds 60)"
rg -q '"leased": true' <<<"${retry_lease}"
delivered_out="$("${repo_dir}/bin/kujo-email" queue apply-result --message-id "${message_id}" --worker worker-a --status-code 250 --enhanced-code 2.0.0 --now-epoch "${next_attempt_at}")"
rg -q '"state": "DELIVERED"' <<<"${delivered_out}"
cancel_delivered="$("${repo_dir}/bin/kujo-email" queue cancel --message-id "${message_id}" --reason too-late --apply)"
rg -q 'EMAIL_QUEUE_CANCEL_STATE_DENIED' <<<"${cancel_delivered}"

crash_send="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to recovery@example.net --kind transactional --subject Recovery --text 'Recovery body' --idempotency-key crash-1)"
crash_message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${crash_send}")"
test -n "${crash_message_id}"
"${repo_dir}/bin/kujo-email" queue lease --worker worker-crash --now-epoch 200 --lease-seconds 60 >/dev/null
active_recovery="$("${repo_dir}/bin/kujo-email" queue recover --now-epoch 259)"
rg -q '"recovered": 0' <<<"${active_recovery}"
expired_recovery="$("${repo_dir}/bin/kujo-email" queue recover --now-epoch 260)"
rg -q '"recovered": 1' <<<"${expired_recovery}"
crash_trace="$("${repo_dir}/bin/kujo-email" trace "${crash_message_id}")"
rg -q 'EMAIL_QUEUE_LEASE_EXPIRED' <<<"${crash_trace}"

python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/dsn_hard.fixture" "${state_dir}/hard.dsn" "${message_id}" customer@gmail.com
python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/dsn_hard.fixture" "${state_dir}/unknown.dsn" em_msg_unknown customer@gmail.com
dsn_unbound="$("${repo_dir}/bin/kujo-email" feedback ingest-dsn --file "${state_dir}/unknown.dsn")"
rg -q 'EMAIL_FEEDBACK_MESSAGE_BINDING_INVALID' <<<"${dsn_unbound}"
dsn_ingest="$("${repo_dir}/bin/kujo-email" feedback ingest-dsn --file "${state_dir}/hard.dsn")"
rg -q '"inserted": 1' <<<"${dsn_ingest}"
rg -q 'EMAIL_BOUNCE_HARD_ADDRESS' <<<"${dsn_ingest}"
dsn_replay="$("${repo_dir}/bin/kujo-email" feedback ingest-dsn --file "${state_dir}/hard.dsn")"
rg -q '"idempotent_replay": true' <<<"${dsn_replay}"
suppressed_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Again --text 'Suppressed body' --idempotency-key order-124)"
rg -q 'EMAIL_SUPPRESSED_HARD_BOUNCE' <<<"${suppressed_out}"

trace_out="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
rg -q 'email.bounced' <<<"${trace_out}"
rg -q 'email.route_changed' <<<"${trace_out}"
rg -q '"body_included": false' <<<"${trace_out}"

marketing_out="$("${repo_dir}/bin/kujo-email" send --from news@example.com --to other@example.net --kind marketing --subject News --text 'News body' --idempotency-key campaign-1)"
rg -q 'EMAIL_POLICY_CONSENT_REQUIRED' <<<"${marketing_out}"

python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/arf_complaint.fixture" "${state_dir}/complaint.arf" "${crash_message_id}" recovery@example.net
python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/arf_complaint.fixture" "${state_dir}/mismatch.arf" "${crash_message_id}" other@example.net
arf_mismatch="$("${repo_dir}/bin/kujo-email" feedback ingest-arf --file "${state_dir}/mismatch.arf")"
rg -q 'EMAIL_FEEDBACK_MESSAGE_BINDING_INVALID' <<<"${arf_mismatch}"
arf_ingest="$("${repo_dir}/bin/kujo-email" feedback ingest-arf --file "${state_dir}/complaint.arf")"
rg -q '"inserted": 1' <<<"${arf_ingest}"
rg -q '"recipient_address_included": false' <<<"${arf_ingest}"
arf_replay="$("${repo_dir}/bin/kujo-email" feedback ingest-arf --file "${state_dir}/complaint.arf")"
rg -q '"idempotent_replay": true' <<<"${arf_replay}"
complaint_suppressed="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to recovery@example.net --kind transactional --subject Again --text 'Suppressed body' --idempotency-key complaint-2)"
rg -q 'EMAIL_SUPPRESSED_COMPLAINT' <<<"${complaint_suppressed}"
feedback_list="$("${repo_dir}/bin/kujo-email" feedback list)"
rg -q '"raw_included": false' <<<"${feedback_list}"
rg -q '"feedback_type": "abuse"' <<<"${feedback_list}"
if rg -q 'recovery@example.net' <<<"${feedback_list}"; then exit 1; fi

guard_send="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to guard@example.net --kind transactional --subject Guard --text 'Guard body' --idempotency-key guard-1)"
guard_message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${guard_send}")"
test -n "${guard_message_id}"

"${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --attempted 100 --accepted 99 --deferred 0 --hard-bounces 0 --complaints 0 --auth-failures 1 --prior-baseline-attempted 100 --healthy-windows 0 --apply >/dev/null
guard_denied="$("${repo_dir}/bin/kujo-email" queue lease --worker worker-guard --now-epoch 10000 --lease-seconds 60)"
rg -q 'DELIVERY_REPUTATION_QUARANTINED' <<<"${guard_denied}"

echo "integration tests: 108 passed"
