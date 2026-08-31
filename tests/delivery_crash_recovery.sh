#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
fixture_pid=""
worker_pid=""
cleanup() {
  if [[ -n "${worker_pid}" ]] && kill -0 "${worker_pid}" 2>/dev/null; then kill "${worker_pid}" 2>/dev/null || true; wait "${worker_pid}" 2>/dev/null || true; fi
  if [[ -n "${fixture_pid}" ]] && kill -0 "${fixture_pid}" 2>/dev/null; then kill "${fixture_pid}" 2>/dev/null || true; wait "${fixture_pid}" 2>/dev/null || true; fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_WIRE_DATE="Mon, 31 Aug 2026 00:00:00 +0000"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/port" --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" --transcript "${fixture_dir}/transcript.json" \
  --auth-username crash-user --auth-password crash-password \
  --hang-before-mail-response "${fixture_dir}/mail-started" &
fixture_pid="$!"
for _ in $(seq 1 100); do [[ -s "${fixture_dir}/port" ]] && break; sleep 0.05; done
test -s "${fixture_dir}/port"
port="$(<"${fixture_dir}/port")"

credential="${fixture_dir}/relay.json"
printf '%s\n' '{"username":"crash-user","password":"crash-password"}' >"${credential}"
chmod 600 "${credential}"
"${repo_dir}/bin/kujo-email" init example.com >/dev/null
dkim_out="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
dkim_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim_out}")"
KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${dkim_record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null
"${repo_dir}/bin/kujo-email" relay add --name crash-fixture --host 127.0.0.1 --port "${port}" \
  --server-name localhost --credential-file "${credential}" --apply >/dev/null
send="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to recipient@example.net \
  --kind transactional --subject Crash --text recovery --idempotency-key crash-delivery-1)"
message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${send}")"
"${repo_dir}/bin/kujo-email" queue lease --worker crash-worker --now-epoch 100 --lease-seconds 5 >/dev/null

KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-relay \
  --message-id "${message_id}" --worker crash-worker --now-epoch 100 \
  --relay crash-fixture --ca-pem-path "${fixture_dir}/cert.pem" --apply \
  >"${fixture_dir}/worker.out" 2>"${fixture_dir}/worker.err" &
worker_pid="$!"
for _ in $(seq 1 200); do [[ -s "${fixture_dir}/mail-started" ]] && break; sleep 0.05; done
test -s "${fixture_dir}/mail-started"
kill "${worker_pid}"
wait "${worker_pid}" 2>/dev/null || true
worker_pid=""

recovered="$("${repo_dir}/bin/kujo-email" queue recover --now-epoch 105)"
rg -q '"recovered": 1' <<<"${recovered}"
trace="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
rg -q '"state": "QUARANTINED"' <<<"${trace}"
rg -q 'EMAIL_DELIVERY_EXECUTION_INTERRUPTED' <<<"${trace}"
status="$("${repo_dir}/bin/kujo-email" queue status)"
rg -q '"state": "QUARANTINED"' <<<"${status}"
if rg -q 'crash-user|crash-password' "${fixture_dir}/worker.out" "${fixture_dir}/worker.err"; then exit 1; fi

echo "delivery crash recovery tests: 8 passed"
