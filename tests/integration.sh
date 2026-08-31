#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
state_dir="$(mktemp -d)"
trap 'rm -rf "${state_dir}"' EXIT
export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${state_dir}"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

init_out="$("${repo_dir}/bin/kujo-email" init example.com)"
rg -q '"readiness": "DNS_PENDING"' <<<"${init_out}"

doctor_out="$("${repo_dir}/bin/kujo-email" doctor --domain example.com --deep)"
rg -q '"state": "SECURITY_FAILED"' <<<"${doctor_out}"
rg -q '"production_send_enabled": false' <<<"${doctor_out}"

send_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Receipt --idempotency-key order-123)"
message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${send_out}")"
test -n "${message_id}"

replay_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Receipt --idempotency-key order-123)"
rg -q '"idempotent_replay": true' <<<"${replay_out}"

lease_out="$("${repo_dir}/bin/kujo-email" queue lease --worker worker-a --now-epoch 100 --lease-seconds 60)"
rg -q '"leased": true' <<<"${lease_out}"
rg -q "${message_id}" <<<"${lease_out}"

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

crash_send="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to recovery@example.net --kind transactional --subject Recovery --idempotency-key crash-1)"
crash_message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${crash_send}")"
test -n "${crash_message_id}"
"${repo_dir}/bin/kujo-email" queue lease --worker worker-crash --now-epoch 200 --lease-seconds 60 >/dev/null
active_recovery="$("${repo_dir}/bin/kujo-email" queue recover --now-epoch 259)"
rg -q '"recovered": 0' <<<"${active_recovery}"
expired_recovery="$("${repo_dir}/bin/kujo-email" queue recover --now-epoch 260)"
rg -q '"recovered": 1' <<<"${expired_recovery}"
crash_trace="$("${repo_dir}/bin/kujo-email" trace "${crash_message_id}")"
rg -q 'EMAIL_QUEUE_LEASE_EXPIRED' <<<"${crash_trace}"

"${repo_dir}/bin/kujo-email" feedback bounce "${message_id}" >/dev/null
suppressed_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Again --idempotency-key order-124)"
rg -q 'EMAIL_SUPPRESSED_HARD_BOUNCE' <<<"${suppressed_out}"

trace_out="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
rg -q 'email.bounced' <<<"${trace_out}"
rg -q '"body_included": false' <<<"${trace_out}"

marketing_out="$("${repo_dir}/bin/kujo-email" send --from news@example.com --to other@example.net --kind marketing --subject News --idempotency-key campaign-1)"
rg -q 'EMAIL_POLICY_CONSENT_REQUIRED' <<<"${marketing_out}"

echo "integration tests: 21 passed"
