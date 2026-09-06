#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-04T12:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null

plan="$("${repo_dir}/bin/kujo-email" unsubscribe configure --base-url https://mail.example.com)"
rg -q 'unsubscribe.configure.plan' <<<"${plan}"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM unsubscribe_configs;')" = "0"
configured="$("${repo_dir}/bin/kujo-email" unsubscribe configure --base-url https://mail.example.com --apply)"
rg -q '"secret_material_included": false' <<<"${configured}"

printf '%s\n' 'do-not-overwrite' >"${fixture_dir}/existing.secret"
existing_denied="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/existing.secret" --apply)"
rg -q 'EMAIL_UNSUBSCRIBE_PRIVATE_OUTPUT_REQUIRED' <<<"${existing_denied}"
test "$(<"${fixture_dir}/existing.secret")" = 'do-not-overwrite'
ln -s "${fixture_dir}/missing-target" "${fixture_dir}/broken-link.secret"
symlink_denied="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/broken-link.secret" --apply)"
rg -q 'EMAIL_UNSUBSCRIBE_PRIVATE_OUTPUT_REQUIRED' <<<"${symlink_denied}"

rotate_plan="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/first.secret")"
rg -q 'unsubscribe.key-rotate.plan' <<<"${rotate_plan}"
test ! -e "${fixture_dir}/first.secret"
first="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/first.secret" --apply)"
first_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${first}")"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${fixture_dir}/first.secret")" = "600"
if rg -q 'unsubsec_' <<<"${first}"; then exit 1; fi

duplicate="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/duplicate.secret" --apply)"
rg -q 'EMAIL_SIGNING_KEY_ROTATION_IN_PROGRESS' <<<"${duplicate}"
first_secret="$(<"${fixture_dir}/first.secret")"
chmod 644 "${fixture_dir}/first.secret"
mode_denied="$("${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${first_id}" --now-epoch 1788523200 --apply)"
rg -q 'EMAIL_SIGNING_KEY_STORAGE_INVALID' <<<"${mode_denied}"
chmod 600 "${fixture_dir}/first.secret"
printf '%s\n' 'corrupted-key-material-that-is-long-enough' >"${fixture_dir}/first.secret"
fingerprint_denied="$("${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${first_id}" --now-epoch 1788523200 --apply)"
rg -q 'EMAIL_SIGNING_KEY_STORAGE_INVALID' <<<"${fingerprint_denied}"
printf '%s\n' "${first_secret}" >"${fixture_dir}/first.secret"
chmod 600 "${fixture_dir}/first.secret"

"${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${first_id}" --now-epoch 1788523200 --apply >/dev/null
marketing="$(env -u KUJO_EMAIL_UNSUBSCRIBE_SECRET -u KUJO_EMAIL_UNSUBSCRIBE_BASE_URL "${repo_dir}/bin/kujo-email" send --from news@example.com --to reader@example.net --kind marketing --consent --subject News --text Body --idempotency-key managed-unsubscribe-1)"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${marketing}")"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT signing_key_id FROM unsubscribe_links WHERE message_id='${message_id}';")" = "${first_id}"

second="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/second.secret" --apply)"
second_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${second}")"
activated="$("${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${second_id}" --now-epoch 1788523200 --grace-until-epoch 1788526800 --apply)"
rg -q '"previous_state": "GRACE"' <<<"${activated}"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT signing_key_id FROM unsubscribe_links WHERE message_id='${message_id}';")" = "${first_id}"

blocked="$("${repo_dir}/bin/kujo-email" unsubscribe key-retire --key-id "${first_id}" --now-epoch 1788526800 --audit-reason 'rotation window complete' --apply)"
rg -q 'EMAIL_SIGNING_KEY_RETIRE_DENIED' <<<"${blocked}"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE queue SET state='DELIVERED' WHERE message_id='${message_id}';"
retire_plan="$("${repo_dir}/bin/kujo-email" unsubscribe key-retire --key-id "${first_id}" --now-epoch 1788526800 --audit-reason 'rotation window complete')"
rg -q 'unsubscribe.key-retire.plan' <<<"${retire_plan}"
retired="$("${repo_dir}/bin/kujo-email" unsubscribe key-retire --key-id "${first_id}" --now-epoch 1788526800 --audit-reason 'rotation window complete' --apply)"
rg -q '"state": "RETIRED"' <<<"${retired}"
test -f "${fixture_dir}/first.secret"

listed="$("${repo_dir}/bin/kujo-email" unsubscribe key-list)"
rg -q "${first_id}" <<<"${listed}"
rg -q "${second_id}" <<<"${listed}"
if rg -q "${fixture_dir}|unsubsec_|rotation window complete" <<<"${listed}"; then exit 1; fi
python3 -c 'import json,jsonschema,sys; p=json.load(sys.stdin); s=json.load(open(sys.argv[1])); [jsonschema.validate(k,s) for k in p["data"]["keys"]]' "${repo_dir}/schemas/signing-key.schema.json" <<<"${listed}"

cross_tenant="$("${repo_dir}/bin/kujo-email" unsubscribe key-activate --tenant other --key-id "${second_id}" --now-epoch 1788523200 --apply)"
rg -q 'EMAIL_SIGNING_KEY_TRANSITION_INVALID' <<<"${cross_tenant}"
cross_list="$("${repo_dir}/bin/kujo-email" unsubscribe key-list --tenant other)"
if rg -q "${first_id}|${second_id}" <<<"${cross_list}"; then exit 1; fi

echo "managed unsubscribe signing-key tests: 40 passed"
