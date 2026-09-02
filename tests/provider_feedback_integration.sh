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
test "$(stat -f '%Lp' "${raw_path}")" = "600"
live_disabled="$("${repo_dir}/bin/kujo-email" provider sync --provider google-postmaster --domain example.com --start-date 2026-09-01 --end-date 2026-09-02)"
rg -q 'EMAIL_PROVIDER_LIVE_DISABLED' <<<"${live_disabled}"

echo "provider feedback integration tests: 23 passed"
