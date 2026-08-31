#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
fixture_pid=""
cleanup() {
  if [[ -n "${fixture_pid}" ]] && kill -0 "${fixture_pid}" 2>/dev/null; then
    kill "${fixture_pid}" 2>/dev/null || true
  fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_WIRE_DATE="Mon, 31 Aug 2026 00:00:00 +0000"
export KUJO_EMAIL_ALLOW_FIXTURE_DELIVERY=1
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1
export KUJO_EMAIL_UNSUBSCRIBE_BASE_URL="https://mail.example.com"
export KUJO_EMAIL_UNSUBSCRIBE_SECRET="0123456789abcdef0123456789abcdef"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/port" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/transcript.json" &
fixture_pid="$!"

for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/port"
fixture_port="$(<"${fixture_dir}/port")"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
pool_out="$("${repo_dir}/bin/kujo-email" ip-pool create --name marketing-fixture --ip 127.0.0.1 --domain example.com --kind marketing --criticality normal --priority 1 --apply)"
pool_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["pool_id"])' <<<"${pool_out}")"
dkim_out="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
dkim_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim_out}")"
"${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${dkim_record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null

send_out="$("${repo_dir}/bin/kujo-email" send \
  --from news@example.com --to customer@example.net --kind marketing --consent \
  --subject News --text $'first\n.hidden' --idempotency-key smtp-interop-1)"
message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${send_out}")"
test -n "${message_id}"

"${repo_dir}/bin/kujo-email" queue lease --worker smtp-fixture --now-epoch 100 --lease-seconds 60 >/dev/null
delivery_out="$("${repo_dir}/bin/kujo-email" queue deliver-fixture \
  --message-id "${message_id}" --worker smtp-fixture --now-epoch 100 \
  --host 127.0.0.1 --port "${fixture_port}" --server-name localhost \
  --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q '"ok": true' <<<"${delivery_out}"
rg -q '"tls": true' <<<"${delivery_out}"
rg -q '"body_included": false' <<<"${delivery_out}"
rg -q '"code": 250' <<<"${delivery_out}"
rg -q '"selector": "k1"' <<<"${delivery_out}"
rg -q '"source_ip": "127.0.0.1"' <<<"${delivery_out}"
rg -q "\"ip_pool_id\": \"${pool_id}\"" <<<"${delivery_out}"

"${repo_dir}/bin/kujo-email" queue apply-result \
  --message-id "${message_id}" --worker smtp-fixture \
  --status-code 250 --enhanced-code 2.0.0 --now-epoch 100 >/dev/null

wait "${fixture_pid}"
fixture_pid=""
rg -q '"commands": \["EHLO", "STARTTLS", "EHLO_TLS", "MAIL_FROM", "RCPT_TO", "DATA", "MESSAGE_DATA", "QUIT"\]' "${fixture_dir}/transcript.json"
rg -q '"dkim_signature_present": true' "${fixture_dir}/transcript.json"
rg -q '"list_unsubscribe_present": true' "${fixture_dir}/transcript.json"
rg -q '"one_click_present": true' "${fixture_dir}/transcript.json"
rg -q '"visible_unsubscribe_present": true' "${fixture_dir}/transcript.json"
trace_out="$("${repo_dir}/bin/kujo-email" trace "${message_id}")"
rg -q 'email.remote_accepted' <<<"${trace_out}"

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/downgrade-port" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/downgrade-transcript.json" \
  --omit-starttls &
fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/downgrade-port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/downgrade-port"
downgrade_port="$(<"${fixture_dir}/downgrade-port")"

downgrade_send="$("${repo_dir}/bin/kujo-email" send \
  --from billing@example.com --to downgrade@example.net --kind transactional \
  --subject Downgrade --text blocked --idempotency-key smtp-downgrade-1)"
downgrade_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${downgrade_send}")"
"${repo_dir}/bin/kujo-email" queue lease --worker smtp-downgrade --now-epoch 200 --lease-seconds 60 >/dev/null
set +e
downgrade_out="$("${repo_dir}/bin/kujo-email" queue deliver-fixture \
  --message-id "${downgrade_id}" --worker smtp-downgrade --now-epoch 200 \
  --host 127.0.0.1 --port "${downgrade_port}" --server-name localhost \
  --ca-pem-path "${fixture_dir}/cert.pem")"
downgrade_exit="$?"
set -e
test "${downgrade_exit}" -eq 0
rg -q '"ok": false' <<<"${downgrade_out}"
rg -q 'SMTP_STARTTLS_REQUIRED' <<<"${downgrade_out}"
wait "${fixture_pid}"
fixture_pid=""
rg -q '"commands": \["EHLO"\]' "${fixture_dir}/downgrade-transcript.json"

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/relay-port" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/relay-transcript.json" \
  --auth-username fixture-user --auth-password fixture-password &
fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/relay-port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/relay-port"
relay_port="$(<"${fixture_dir}/relay-port")"
set +e
relay_out="$(KUJO_EMAIL_RELAY_FIXTURE_CA="${fixture_dir}/cert.pem" \
  KUJO_EMAIL_RELAY_FIXTURE_PORT="${relay_port}" \
  KUJO_EMAIL_RELAY_FIXTURE_USERNAME=fixture-user \
  KUJO_EMAIL_RELAY_FIXTURE_PASSWORD=fixture-password \
  "${KUJO_BIN}" run "${repo_dir}/tests/smtp_relay_fixture.kujo")"
relay_exit="$?"
set -e
if [[ "${relay_exit}" -ne 0 ]]; then
  echo "${relay_out}" >&2
  exit "${relay_exit}"
fi
rg -q 'smtp relay fixture: 6 passed' <<<"${relay_out}"
wait "${fixture_pid}"
fixture_pid=""
rg -q '"commands": \["EHLO", "STARTTLS", "EHLO_TLS", "AUTH_LOGIN", "MAIL_FROM", "RCPT_TO", "DATA", "MESSAGE_DATA", "QUIT"\]' "${fixture_dir}/relay-transcript.json"
rg -q '"authenticated": true' "${fixture_dir}/relay-transcript.json"
if rg -q 'fixture-user|fixture-password' "${fixture_dir}/relay-transcript.json"; then
  echo "relay fixture leaked credentials" >&2
  exit 1
fi

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/durable-relay-port" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/durable-relay-transcript.json" \
  --auth-username durable-user --auth-password durable-password &
fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/durable-relay-port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/durable-relay-port"
durable_relay_port="$(<"${fixture_dir}/durable-relay-port")"
durable_credential="${fixture_dir}/durable-relay.json"
printf '%s\n' '{"username":"durable-user","password":"durable-password"}' >"${durable_credential}"
chmod 600 "${durable_credential}"
"${repo_dir}/bin/kujo-email" relay add --name durable-fixture --host 127.0.0.1 \
  --port "${durable_relay_port}" --server-name localhost \
  --credential-file "${durable_credential}" --apply >/dev/null
durable_send="$("${repo_dir}/bin/kujo-email" send \
  --from billing@example.com --to relay@example.net --kind transactional \
  --subject Relay --text delivered --idempotency-key smtp-relay-durable-1)"
durable_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${durable_send}")"
"${repo_dir}/bin/kujo-email" queue recover --now-epoch 300 >/dev/null
"${repo_dir}/bin/kujo-email" queue lease --worker durable-relay --now-epoch 300 --lease-seconds 60 >/dev/null
live_denied="$(KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 "${repo_dir}/bin/kujo-email" queue deliver-relay \
  --message-id "${durable_id}" --worker durable-relay --now-epoch 300 --relay durable-fixture --apply)"
rg -q 'EMAIL_PRODUCTION_READINESS_REQUIRED' <<<"${live_denied}"
rg -q '"network_attempted": false' <<<"${live_denied}"
relay_plan="$(KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-relay \
  --message-id "${durable_id}" --worker durable-relay --now-epoch 300 \
  --relay durable-fixture --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q 'queue.deliver-relay.plan' <<<"${relay_plan}"
rg -q '"network_attempted": false' <<<"${relay_plan}"
relay_delivery="$(KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-relay \
  --message-id "${durable_id}" --worker durable-relay --now-epoch 300 \
  --relay durable-fixture --ca-pem-path "${fixture_dir}/cert.pem" --apply)"
rg -q '"state": "DELIVERED"' <<<"${relay_delivery}"
rg -q '"authenticated": true' <<<"${relay_delivery}"
rg -q '"secret_material_included": false' <<<"${relay_delivery}"
if rg -q 'durable-user|durable-password' <<<"${relay_delivery}"; then exit 1; fi
wait "${fixture_pid}"
fixture_pid=""
rg -q '"authenticated": true' "${fixture_dir}/durable-relay-transcript.json"
durable_trace="$("${repo_dir}/bin/kujo-email" trace "${durable_id}")"
rg -q 'email.remote_accepted' <<<"${durable_trace}"
rg -q 'EMAIL_RELAY_EXECUTION_STARTED' <<<"${durable_trace}"

echo "smtp interoperability tests: 42 passed"
