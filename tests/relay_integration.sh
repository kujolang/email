#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
cleanup() { rm -rf "${fixture_dir}"; }
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

credential_file="${fixture_dir}/relay.json"
printf '%s\n' '{"username":"fixture-user","password":"fixture-password"}' >"${credential_file}"
chmod 600 "${credential_file}"

plan="$("${repo_dir}/bin/kujo-email" relay add --name primary --host relay.example.net --port 587 --server-name relay.example.net --credential-file "${credential_file}")"
rg -q 'relay.add.plan' <<<"${plan}"
rg -q '"credential_valid": true' <<<"${plan}"
rg -q '"secret_material_included": false' <<<"${plan}"
if rg -q 'fixture-user|fixture-password' <<<"${plan}"; then exit 1; fi

empty="$("${repo_dir}/bin/kujo-email" relay list)"
rg -q '"relays": \[\]' <<<"${empty}"

applied="$("${repo_dir}/bin/kujo-email" relay add --name primary --host relay.example.net --port 587 --server-name relay.example.net --credential-file "${credential_file}" --apply)"
rg -q '"applied": true' <<<"${applied}"
rg -q '"auth_mechanism": "LOGIN"' <<<"${applied}"
if rg -q "${credential_file}|fixture-user|fixture-password" <<<"${applied}"; then exit 1; fi

shown="$("${repo_dir}/bin/kujo-email" relay show --name primary)"
rg -q '"credential_ready": true' <<<"${shown}"
rg -q '"secret_material_included": false' <<<"${shown}"

route="$("${repo_dir}/bin/kujo-email" route plan --destination example.net --mode relay --relay-config primary)"
rg -q '"transport": "relay"' <<<"${route}"
rg -q '"credential_ref": "relay:' <<<"${route}"
rg -q '"secret_material_included": false' <<<"${route}"

unsafe_file="${fixture_dir}/unsafe.json"
printf '%s\n' '{"username":"bad","password":"bad"}' >"${unsafe_file}"
chmod 644 "${unsafe_file}"
unsafe="$("${repo_dir}/bin/kujo-email" relay add --name unsafe --host relay.example.net --credential-file "${unsafe_file}" --apply)"
rg -q 'EMAIL_RELAY_CREDENTIAL_FILE_UNSAFE' <<<"${unsafe}"

symlink_file="${fixture_dir}/linked.json"
ln -s "${credential_file}" "${symlink_file}"
linked="$("${repo_dir}/bin/kujo-email" relay add --name linked --host relay.example.net --credential-file "${symlink_file}" --apply)"
rg -q 'EMAIL_RELAY_CREDENTIAL_FILE_UNSAFE' <<<"${linked}"

denied_remove="$("${repo_dir}/bin/kujo-email" relay remove --name primary --apply)"
rg -q 'EMAIL_RELAY_REMOVE_REASON_REQUIRED' <<<"${denied_remove}"
remove_plan="$("${repo_dir}/bin/kujo-email" relay remove --name primary --reason migration)"
rg -q 'relay.remove.plan' <<<"${remove_plan}"
removed="$("${repo_dir}/bin/kujo-email" relay remove --name primary --reason migration --apply)"
rg -q '"credential_file_removed": false' <<<"${removed}"
rg -q '"applied": true' <<<"${removed}"
rg -q '"relays": \[\]' <<<"$("${repo_dir}/bin/kujo-email" relay list)"

echo "relay integration tests: 18 passed"
