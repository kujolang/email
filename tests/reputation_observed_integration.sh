#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
send_out="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to receiver@gmail.com --kind transactional --subject Signals --text 'Signals body' --idempotency-key signal-1)"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${send_out}")"

"${repo_dir}/bin/kujo-email" queue lease --worker signal-worker --now-epoch 100 --lease-seconds 60 >/dev/null
deferred="$("${repo_dir}/bin/kujo-email" queue apply-result --message-id "${message_id}" --worker signal-worker --status-code 451 --enhanced-code 4.7.28 --now-epoch 100)"
next_attempt="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["decision"]["next_attempt_at"])' <<<"${deferred}")"
"${repo_dir}/bin/kujo-email" queue lease --worker signal-worker --now-epoch "${next_attempt}" --lease-seconds 60 >/dev/null
"${repo_dir}/bin/kujo-email" queue apply-result --message-id "${message_id}" --worker signal-worker --status-code 250 --enhanced-code 2.0.0 --now-epoch "${next_attempt}" >/dev/null

plan="$("${repo_dir}/bin/kujo-email" reputation evaluate-observed --domain example.com --destination google --kind transactional --since-epoch 0 --until-epoch 1000000)"
rg -q 'reputation.evaluate-observed.plan' <<<"${plan}"
rg -q '"attempted": 2' <<<"${plan}"
rg -q '"accepted": 1' <<<"${plan}"
rg -q '"deferred": 1' <<<"${plan}"
rg -q '"fact_count": 4' <<<"${plan}"
rg -q 'REPUTATION_DEFERRAL_SPIKE' <<<"${plan}"

applied="$("${repo_dir}/bin/kujo-email" reputation evaluate-observed --domain example.com --destination google --kind transactional --since-epoch 0 --until-epoch 1000000 --apply)"
rg -q '"state": "THROTTLED"' <<<"${applied}"
rg -q '"global_state_changed": false' <<<"${applied}"
rg -q '"idempotent_replay": false' <<<"${applied}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT destination || ':' || message_kind || ':' || state FROM reputation_snapshots ORDER BY rowid DESC LIMIT 1;")" = "google:transactional:THROTTLED"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT reputation_state FROM domains WHERE domain='example.com';")" = "NEW"
replay="$("${repo_dir}/bin/kujo-email" reputation evaluate-observed --domain example.com --destination google --kind transactional --since-epoch 0 --until-epoch 1000000 --apply)"
rg -q '"idempotent_replay": true' <<<"${replay}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM reputation_snapshots;')" = "1"

late_send="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to late@gmail.com --kind transactional --subject Late --text 'Late body' --idempotency-key signal-late)"
late_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${late_send}")"
"${repo_dir}/bin/kujo-email" queue lease --worker late-worker --now-epoch 500 --lease-seconds 60 >/dev/null
"${repo_dir}/bin/kujo-email" queue apply-result --message-id "${late_id}" --worker late-worker --status-code 250 --enhanced-code 2.0.0 --now-epoch 500 >/dev/null
late_apply="$("${repo_dir}/bin/kujo-email" reputation evaluate-observed --domain example.com --destination google --kind transactional --since-epoch 0 --until-epoch 1000000 --apply)"
rg -q '"attempted": 3' <<<"${late_apply}"
rg -q '"accepted": 2' <<<"${late_apply}"
rg -q '"idempotent_replay": false' <<<"${late_apply}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM reputation_snapshots;')" = "2"

"${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination google --kind transactional --attempted 100 --accepted 99 --deferred 0 --hard-bounces 0 --complaints 0 --auth-failures 1 --prior-baseline-attempted 100 --healthy-windows 0 --apply >/dev/null
held="$("${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination google --kind transactional --attempted 1000 --accepted 940 --hard-bounces 50 --complaints 1 --prior-baseline-attempted 1000 --apply)"
python3 -c 'import json,sys; value=json.load(sys.stdin); result=value["data"]["result"]; assert value["ok"] and result["state"] == "QUARANTINED" and result["manual_release_required"] and result["limits"] == {"rate_per_hour":0,"concurrency":0}' <<<"${held}"
gmail_send="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to blocked@gmail.com --kind transactional --subject Guard --text 'Guard body' --idempotency-key signal-google-guard)"
gmail_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${gmail_send}")"
gmail_guard="$("${repo_dir}/bin/kujo-email" queue lease --worker guard-worker --now-epoch 1000001 --lease-seconds 60)"
rg -q 'DELIVERY_REPUTATION_QUARANTINED' <<<"${gmail_guard}"
rg -q "${gmail_id}" <<<"${gmail_guard}"

yahoo_send="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to allowed@yahoo.com --kind transactional --subject Isolation --text 'Isolation body' --idempotency-key signal-yahoo-allowed)"
yahoo_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${yahoo_send}")"
yahoo_lease="$("${repo_dir}/bin/kujo-email" queue lease --worker yahoo-worker --now-epoch 1000001 --lease-seconds 60)"
rg -q '"leased": true' <<<"${yahoo_lease}"
rg -q "${yahoo_id}" <<<"${yahoo_lease}"

empty="$("${repo_dir}/bin/kujo-email" reputation evaluate-observed --domain example.com --destination apple --kind transactional --since-epoch 0 --until-epoch 1000000)"
rg -q 'EMAIL_REPUTATION_SIGNALS_EMPTY' <<<"${empty}"
invalid="$("${repo_dir}/bin/kujo-email" reputation evaluate-observed --domain example.com --since-epoch 0 --until-epoch 2678401)"
rg -q 'EMAIL_REPUTATION_WINDOW_INVALID' <<<"${invalid}"

echo "observed reputation integration tests: 29 passed"
