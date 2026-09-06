#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-02T02:00:00Z"

credential="${fixture_dir}/google-credential.json"
printf '%s\n' '{"access_token":"fixture-google-access-token-123456789"}' >"${credential}"
chmod 600 "${credential}"
fixture="${fixture_dir}/postmaster.json"
printf '%s\n' '{"domainStats":[{"metric":"spam_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.004}},{"metric":"spf_success_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.99}},{"metric":"dkim_success_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.98}},{"metric":"dmarc_success_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.97}},{"metric":"inbound_tls_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":1.0}},{"metric":"reject_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.01}},{"metric":"temp_fail_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.12}}]}' >"${fixture}"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
plan_a="$("${repo_dir}/bin/kujo-email" provider add --provider google-postmaster --domain example.com --credential-path "${credential}")"
plan_b="$("${repo_dir}/bin/kujo-email" provider add --provider google-postmaster --domain example.com --credential-path "${credential}")"
test "${plan_a}" = "${plan_b}"
rg -q 'EMAIL_PROVIDER_INTEGRATION_PLANNED' <<<"${plan_a}"
if rg -q 'fixture-google-access-token' <<<"${plan_a}"; then exit 1; fi

applied="$("${repo_dir}/bin/kujo-email" provider add --provider google-postmaster --domain example.com --credential-path "${credential}" --apply)"
rg -q 'EMAIL_PROVIDER_INTEGRATION_APPLIED' <<<"${applied}"
if rg -q 'fixture-google-access-token' <<<"${applied}"; then exit 1; fi

sync="$(KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE=1 "${repo_dir}/bin/kujo-email" provider sync \
  --provider google-postmaster --domain example.com --source "${fixture}" --observed-epoch 1788307200)"
rg -q 'EMAIL_PROVIDER_OBSERVATION_RECORDED' <<<"${sync}"
rg -q '"stat_count": 1' <<<"${sync}"
rg -q '"raw_included": false' <<<"${sync}"
if rg -q 'fixture-google-access-token' <<<"${sync}"; then exit 1; fi

replay="$(KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE=1 "${repo_dir}/bin/kujo-email" provider sync \
  --provider google-postmaster --domain example.com --source "${fixture}" --observed-epoch 1788307200)"
rg -q '"idempotent_replay": true' <<<"${replay}"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM provider_reputation_observations;')" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT json_extract(normalized_json,'$.stats[0].domain_reputation') FROM provider_reputation_observations;")" = "BAD"

status="$("${repo_dir}/bin/kujo-email" provider status --provider google-postmaster --domain example.com)"
rg -q '"configured": true' <<<"${status}"
rg -q '"latest_external_reputation": "BAD"' <<<"${status}"
rg -q 'REPUTATION_GOOGLE_POSTMASTER_BAD' <<<"${status}"
rg -q 'evidence:provider:' <<<"${status}"
if rg -q 'credential_path|access_token|domainStats' <<<"${status}"; then exit 1; fi

raw_path="$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT raw_path FROM provider_reputation_observations;')"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${raw_path}")" = "600"
live_disabled="$("${repo_dir}/bin/kujo-email" provider sync --provider google-postmaster --domain example.com --start-date 2026-09-01 --end-date 2026-09-02)"
rg -q 'EMAIL_PROVIDER_LIVE_DISABLED' <<<"${live_disabled}"

microsoft_credential="${fixture_dir}/microsoft-credential.json"
printf '%s\n' '{"access_url":"https://substrate.office.com/ip-domain-management-snds/SNDS/Auto?key=fixture-microsoft-secret-123456789"}' >"${microsoft_credential}"
chmod 600 "${microsoft_credential}"
microsoft_fixture="${fixture_dir}/snds.json"
printf '%s\n' '{"schema":"microsoft-snds-operator-export.v1","records":[{"date":"2026-09-01","ip":"192.0.2.10","rcpt_commands":100,"data_commands":90,"message_recipients":100,"filtered_recipients":25,"complaints":1,"filter_result":"red","sample_helo":"mail.example.com","sample_mail_from":"bounce@example.com","comments":["fixture degradation"]}]}' >"${microsoft_fixture}"

microsoft_plan_a="$("${repo_dir}/bin/kujo-email" provider add --provider microsoft-snds --domain example.com --credential-path "${microsoft_credential}")"
microsoft_plan_b="$("${repo_dir}/bin/kujo-email" provider add --provider microsoft-snds --domain example.com --credential-path "${microsoft_credential}")"
test "${microsoft_plan_a}" = "${microsoft_plan_b}"
rg -q 'EMAIL_PROVIDER_INTEGRATION_PLANNED' <<<"${microsoft_plan_a}"
if rg -q 'fixture-microsoft-secret' <<<"${microsoft_plan_a}"; then exit 1; fi

microsoft_applied="$("${repo_dir}/bin/kujo-email" provider add --provider microsoft-snds --domain example.com --credential-path "${microsoft_credential}" --apply)"
rg -q 'EMAIL_PROVIDER_INTEGRATION_APPLIED' <<<"${microsoft_applied}"
if rg -q 'fixture-microsoft-secret|access_url|credential_path' <<<"${microsoft_applied}"; then exit 1; fi

microsoft_sync="$(KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE=1 "${repo_dir}/bin/kujo-email" provider sync --provider microsoft-snds --domain example.com --source "${microsoft_fixture}" --observed-epoch 1788307200)"
rg -q 'EMAIL_PROVIDER_OBSERVATION_RECORDED' <<<"${microsoft_sync}"
rg -q '"provider": "microsoft-snds"' <<<"${microsoft_sync}"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT json_extract(normalized_json,'$.stats[0].domain_reputation') FROM provider_reputation_observations WHERE provider='microsoft-snds';")" = "BAD"

microsoft_status="$("${repo_dir}/bin/kujo-email" provider status --provider microsoft-snds --domain example.com)"
rg -q '"latest_external_reputation": "BAD"' <<<"${microsoft_status}"
rg -q 'REPUTATION_MICROSOFT_SNDS_BAD' <<<"${microsoft_status}"
if rg -q 'fixture-microsoft-secret|access_url|credential_path|records' <<<"${microsoft_status}"; then exit 1; fi

microsoft_message="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to user@outlook.com --kind transactional --subject Notice --text body --idempotency-key microsoft-guard)"
microsoft_message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${microsoft_message}")"
microsoft_guard="$("${repo_dir}/bin/kujo-email" queue lease --worker microsoft-worker --now-epoch 1788307200 --lease-seconds 60)"
rg -q 'DELIVERY_REPUTATION_QUARANTINED' <<<"${microsoft_guard}"
rg -q '"external_reputation": "BAD"' <<<"${microsoft_guard}"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT state FROM messages WHERE id='${microsoft_message_id}';")" = "DEFERRED"

invalid_origin="${fixture_dir}/invalid-origin.json"
printf '%s\n' '{"access_url":"https://attacker.example/ip-domain-management-snds/SNDS/Auto?key=fixture-microsoft-secret"}' >"${invalid_origin}"
chmod 600 "${invalid_origin}"
invalid_add="$("${repo_dir}/bin/kujo-email" provider add --provider microsoft-snds --domain example.com --credential-path "${invalid_origin}")"
rg -q 'MICROSOFT_SNDS_ACCESS_URL_INVALID' <<<"${invalid_add}"

echo "provider feedback integration tests: 40 passed"
