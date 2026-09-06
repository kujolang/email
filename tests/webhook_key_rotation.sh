#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-04T12:00:00Z"
export KUJO_EMAIL_ALLOW_INSECURE_WEBHOOK_FIXTURE=1

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
printf '%s\n' 'do-not-overwrite' >"${fixture_dir}/existing.secret"
existing_denied="$("${repo_dir}/bin/kujo-email" webhook add --name existing-path --url http://127.0.0.1:1/hook --events email.accepted --secret-output-file "${fixture_dir}/existing.secret" --apply)"
rg -q 'EMAIL_WEBHOOK_PRIVATE_OUTPUT_REQUIRED' <<<"${existing_denied}"
test "$(<"${fixture_dir}/existing.secret")" = 'do-not-overwrite'
added="$("${repo_dir}/bin/kujo-email" webhook add --name rotating --url http://127.0.0.1:1/hook --events email.accepted --secret-output-file "${fixture_dir}/old.secret" --apply)"
webhook_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["webhook_id"])' <<<"${added}")"
old_key_id="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT id FROM signing_keys WHERE owner_id='${webhook_id}' AND state='ACTIVE';")"

plan="$("${repo_dir}/bin/kujo-email" webhook key-rotate --id "${webhook_id}" --secret-output-file "${fixture_dir}/new.secret")"
rg -q 'webhook.key-rotate.plan' <<<"${plan}"
test ! -e "${fixture_dir}/new.secret"
rotated="$("${repo_dir}/bin/kujo-email" webhook key-rotate --id "${webhook_id}" --secret-output-file "${fixture_dir}/new.secret" --apply)"
new_key_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${rotated}")"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${fixture_dir}/new.secret")" = "600"
if rg -q 'whsec_' <<<"${rotated}"; then exit 1; fi
duplicate="$("${repo_dir}/bin/kujo-email" webhook key-rotate --id "${webhook_id}" --secret-output-file "${fixture_dir}/duplicate.secret" --apply)"
rg -q 'EMAIL_SIGNING_KEY_ROTATION_IN_PROGRESS' <<<"${duplicate}"
original_secret="$(<"${fixture_dir}/new.secret")"
printf '%s\n' 'corrupted-key-material-that-is-long-enough' >"${fixture_dir}/new.secret"
corrupt_denied="$("${repo_dir}/bin/kujo-email" webhook key-activate --id "${webhook_id}" --key-id "${new_key_id}" --now-epoch 1788523200 --grace-until-epoch 1788526800 --apply)"
rg -q 'EMAIL_SIGNING_KEY_STORAGE_INVALID' <<<"${corrupt_denied}"
printf '%s\n' "${original_secret}" >"${fixture_dir}/new.secret"
chmod 600 "${fixture_dir}/new.secret"

activation_plan="$("${repo_dir}/bin/kujo-email" webhook key-activate --id "${webhook_id}" --key-id "${new_key_id}" --now-epoch 1788523200 --grace-until-epoch 1788526800)"
rg -q 'webhook.key-activate.plan' <<<"${activation_plan}"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT state FROM signing_keys WHERE id='${new_key_id}';")" = "NEXT"
activated="$("${repo_dir}/bin/kujo-email" webhook key-activate --id "${webhook_id}" --key-id "${new_key_id}" --now-epoch 1788523200 --grace-until-epoch 1788526800 --apply)"
rg -q '"previous_state": "GRACE"' <<<"${activated}"
grace_rotation="$("${repo_dir}/bin/kujo-email" webhook key-rotate --id "${webhook_id}" --secret-output-file "${fixture_dir}/third.secret" --apply)"
rg -q 'EMAIL_SIGNING_KEY_ROTATION_IN_PROGRESS' <<<"${grace_rotation}"
cross_list="$("${repo_dir}/bin/kujo-email" webhook key-list --tenant other --id "${webhook_id}")"
rg -q 'EMAIL_WEBHOOK_UNKNOWN' <<<"${cross_list}"

python3 "${repo_dir}/tests/webhook_fixture.py" "${fixture_dir}/new.secret" "${fixture_dir}/port" "${fixture_dir}/observations.jsonl" "${fixture_dir}/old.secret" &
server_pid="$!"
for _ in $(seq 1 200); do
  [[ -s "${fixture_dir}/port" ]] && break
  sleep 0.025
done
port="$(<"${fixture_dir}/port")"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE webhooks SET url='http://127.0.0.1:${port}/hook' WHERE id='${webhook_id}';"

"${repo_dir}/bin/kujo-email" send --from billing@example.com --to first@example.net --kind transactional --subject Rotation --text Test --idempotency-key rotation-1 >/dev/null
delivery_id="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT id FROM webhook_deliveries WHERE webhook_id='${webhook_id}' ORDER BY created_at,id LIMIT 1;")"
delivered="$("${repo_dir}/bin/kujo-email" webhook deliver --id "${delivery_id}" --worker rotation-worker --now-epoch 1788523201)"
rg -q '"state": "DELIVERED"' <<<"${delivered}"

early="$("${repo_dir}/bin/kujo-email" webhook key-retire --id "${webhook_id}" --key-id "${old_key_id}" --now-epoch 1788526799 --audit-reason 'receiver rotation complete' --apply)"
rg -q 'EMAIL_SIGNING_KEY_RETIRE_DENIED' <<<"${early}"
retire_plan="$("${repo_dir}/bin/kujo-email" webhook key-retire --id "${webhook_id}" --key-id "${old_key_id}" --now-epoch 1788526800 --audit-reason 'receiver rotation complete')"
rg -q 'webhook.key-retire.plan' <<<"${retire_plan}"
retired="$("${repo_dir}/bin/kujo-email" webhook key-retire --id "${webhook_id}" --key-id "${old_key_id}" --now-epoch 1788526800 --audit-reason 'receiver rotation complete' --apply)"
rg -q '"state": "RETIRED"' <<<"${retired}"
test -f "${fixture_dir}/old.secret"

listed="$("${repo_dir}/bin/kujo-email" webhook key-list --id "${webhook_id}")"
rg -q "${new_key_id}" <<<"${listed}"
rg -q "${old_key_id}" <<<"${listed}"
if rg -q "${fixture_dir}|whsec_" <<<"${listed}"; then exit 1; fi
python3 -c 'import json,jsonschema,sys; p=json.load(sys.stdin); s=json.load(open(sys.argv[1])); [jsonschema.validate(k,s) for k in p["data"]["keys"]]' "${repo_dir}/schemas/signing-key.schema.json" <<<"${listed}"

python3 - "${fixture_dir}/observations.jsonl" "${new_key_id}" "${old_key_id}" <<'PY'
import json
import pathlib
import sys
row = json.loads(pathlib.Path(sys.argv[1]).read_text().strip())
assert row["signature_valid"] is True
assert row["previous_signature_valid"] is True
assert row["key_id"] == sys.argv[2]
assert row["previous_key_id"] == sys.argv[3]
PY

echo "webhook signing-key rotation tests: 34 passed"
