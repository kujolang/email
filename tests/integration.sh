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

"${repo_dir}/bin/kujo-email" feedback bounce "${message_id}" >/dev/null
suppressed_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@gmail.com --kind transactional --subject Again --idempotency-key order-124)"
rg -q 'EMAIL_SUPPRESSED_HARD_BOUNCE' <<<"${suppressed_out}"

trace_out="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
rg -q 'email.bounced' <<<"${trace_out}"
rg -q '"body_included": false' <<<"${trace_out}"

marketing_out="$("${repo_dir}/bin/kujo-email" send --from news@example.com --to other@example.net --kind marketing --subject News --idempotency-key campaign-1)"
rg -q 'EMAIL_POLICY_CONSENT_REQUIRED' <<<"${marketing_out}"

echo "integration tests: 9 passed"

