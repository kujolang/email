#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
cleanup() { rm -rf "${fixture_dir}"; }
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
first="$("${repo_dir}/bin/kujo-email" route plan --message-id em_msg_route --destination example.net --mode direct --source-ip 192.0.2.10 --mx-fixture-file "${repo_dir}/tests/fixtures/mx-route.json")"
second="$("${repo_dir}/bin/kujo-email" route plan --message-id em_msg_route --destination example.net --mode direct --source-ip 192.0.2.10 --mx-fixture-file "${repo_dir}/tests/fixtures/mx-route.json")"
test "${first}" = "${second}"
rg -q '"host": "mx1.example.net"' <<<"${first}"
rg -q '"source_ip": "192.0.2.10"' <<<"${first}"
rg -q '"message_sent": false' <<<"${first}"
rg -q '"fixture": true' <<<"${first}"

set +e
null_out="$("${repo_dir}/bin/kujo-email" route plan --destination example.net --mode direct --mx-fixture-file "${repo_dir}/tests/fixtures/mx-null.json")"
null_exit="$?"
set -e
test "${null_exit}" = "0"
rg -q 'EMAIL_ROUTE_NULL_MX' <<<"${null_out}"

relay="$("${repo_dir}/bin/kujo-email" route plan --message-id em_msg_relay --destination example.net --mode relay --relay-host relay.example.org --relay-port 587 --relay-credential-ref relay:primary)"
rg -q '"transport": "relay"' <<<"${relay}"
rg -q '"auth_required": true' <<<"${relay}"

echo "routing integration tests: 10 passed"
