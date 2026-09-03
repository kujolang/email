#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-03T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination google --kind transactional \
  --attempted 10 --accepted 10 --baseline-rate-per-hour 100 --baseline-concurrency 2 --apply >/dev/null
KUJO_EMAIL_NOW="2026-09-03T00:00:01Z" "${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination all --kind all \
  --attempted 10 --accepted 10 --baseline-rate-per-hour 100 --baseline-concurrency 20 --apply >/dev/null
KUJO_EMAIL_NOW="2026-09-03T00:00:02Z" "${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination all --kind all \
  --attempted 10 --accepted 10 --baseline-rate-per-hour 100 --baseline-concurrency 20 --apply >/dev/null

first="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to first@gmail.com --kind transactional --subject First --text one --idempotency-key destination-1)"
second="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to second@gmail.com --kind transactional --subject Second --text two --idempotency-key destination-2)"
first_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${first}")"
second_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${second}")"
lease_one="$(${repo_dir}/bin/kujo-email queue lease --worker google-1 --now-epoch 100 --lease-seconds 60)"
lease_two="$(${repo_dir}/bin/kujo-email queue lease --worker google-2 --now-epoch 100 --lease-seconds 60)"
rg -q '"destination_scope": "google"' <<<"${lease_one}"
rg -q '"concurrency_ceiling": 2' <<<"${lease_one}"
rg -q '"destination_scope": "google"' <<<"${lease_two}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM queue WHERE message_id IN ('${first_id}','${second_id}') AND state='SENDING';")" = "2"

third="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to third@gmail.com --kind transactional --subject Third --text three --idempotency-key destination-3)"
yahoo="$(${repo_dir}/bin/kujo-email send --from sender@example.com --to other@yahoo.com --kind transactional --subject Other --text four --idempotency-key destination-4)"
third_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${third}")"
yahoo_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${yahoo}")"
next_one="$(${repo_dir}/bin/kujo-email queue lease --worker next-1 --now-epoch 100 --lease-seconds 60)"
next_two="$(${repo_dir}/bin/kujo-email queue lease --worker next-2 --now-epoch 100 --lease-seconds 60)"
combined="${next_one}${next_two}"
rg -q 'DELIVERY_CONCURRENCY_CEILING' <<<"${combined}"
rg -q "${third_id}" <<<"${combined}"
rg -q "${yahoo_id}" <<<"${combined}"
rg -q '"leased": true' <<<"${combined}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM queue WHERE message_id='${third_id}';")" = "DEFERRED"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM queue WHERE message_id='${yahoo_id}';")" = "SENDING"

echo "scheduler destination tests: 15 passed"
