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

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" unsubscribe configure --base-url https://mail.example.com --apply >/dev/null
unsubscribe_key_out="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/unsubscribe-1.secret" --apply)"
unsubscribe_key_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${unsubscribe_key_out}")"
"${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${unsubscribe_key_id}" --now-epoch 100 --apply >/dev/null
pool_out="$("${repo_dir}/bin/kujo-email" ip-pool create --name marketing-fixture --ip 127.0.0.1 --domain example.com --kind marketing --criticality normal --priority 1 --apply)"
pool_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["pool_id"])' <<<"${pool_out}")"
"${repo_dir}/bin/kujo-email" ip-pool verify --pool marketing-fixture --apply >/dev/null
dkim_out="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
dkim_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim_out}")"
"${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${dkim_record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null

send_out="$("${repo_dir}/bin/kujo-email" send \
  --from news@example.com --to customer@example.net --kind marketing --consent \
  --subject News --text $'first\n.hidden' --idempotency-key smtp-interop-1)"
message_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${send_out}")"
test -n "${message_id}"

# Rotate after acceptance. Materialization must continue to use the immutable
# key referenced by the queued message, not the new active key.
unsubscribe_next_out="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/unsubscribe-2.secret" --apply)"
unsubscribe_next_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${unsubscribe_next_out}")"
"${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${unsubscribe_next_id}" --now-epoch 100 --grace-until-epoch 3700 --apply >/dev/null
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT signing_key_id FROM unsubscribe_links WHERE message_id='${message_id}';")" = "${unsubscribe_key_id}"

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/port" \
  --ready-file "${fixture_dir}/port.ready" \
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

"${repo_dir}/bin/kujo-email" queue lease --worker smtp-fixture --now-epoch 100 --lease-seconds 60 >/dev/null
touch "${fixture_dir}/port.ready"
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
  --ready-file "${fixture_dir}/downgrade-port.ready" \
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
touch "${fixture_dir}/downgrade-port.ready"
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
"${repo_dir}/bin/kujo-email" queue apply-result \
  --message-id "${downgrade_id}" --worker smtp-downgrade \
  --status-code 451 --enhanced-code 4.7.5 --now-epoch 200 >/dev/null

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/eight-bit-port" \
  --ready-file "${fixture_dir}/eight-bit-port.ready" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/eight-bit-transcript.json" \
  --omit-8bitmime &
fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/eight-bit-port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/eight-bit-port"
eight_bit_port="$(<"${fixture_dir}/eight-bit-port")"
eight_bit_send="$("${repo_dir}/bin/kujo-email" send \
  --from billing@example.com --to capability@example.net --kind transactional \
  --subject Capability --text 'blocked — eight bit' --idempotency-key smtp-eight-bit-1)"
eight_bit_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${eight_bit_send}")"
"${repo_dir}/bin/kujo-email" queue recover --now-epoch 250 >/dev/null
"${repo_dir}/bin/kujo-email" queue lease --worker smtp-eight-bit --now-epoch 250 --lease-seconds 60 >/dev/null
touch "${fixture_dir}/eight-bit-port.ready"
eight_bit_out="$("${repo_dir}/bin/kujo-email" queue deliver-fixture \
  --message-id "${eight_bit_id}" --worker smtp-eight-bit --now-epoch 250 \
  --host 127.0.0.1 --port "${eight_bit_port}" --server-name localhost \
  --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q '"ok": true' <<<"${eight_bit_out}"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT wire_requires_8bitmime FROM messages WHERE id='${eight_bit_id}';")" = "0"
wait "${fixture_pid}"
fixture_pid=""
rg -q '"commands": \["EHLO", "STARTTLS", "EHLO_TLS", "MAIL_FROM", "RCPT_TO", "DATA", "MESSAGE_DATA", "QUIT"\]' "${fixture_dir}/eight-bit-transcript.json"
rg -q '"eight_bit_mime": false' "${fixture_dir}/eight-bit-transcript.json"
"${repo_dir}/bin/kujo-email" queue apply-result \
  --message-id "${eight_bit_id}" --worker smtp-eight-bit \
  --status-code 250 --enhanced-code 2.0.0 --now-epoch 250 >/dev/null

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/direct-port" \
  --ready-file "${fixture_dir}/direct-port.ready" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/direct-transcript.json" &
fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/direct-port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/direct-port"
direct_port="$(<"${fixture_dir}/direct-port")"
direct_send="$("${repo_dir}/bin/kujo-email" send \
  --from news@example.com --to direct@example.net --kind marketing --consent \
  --subject Direct --text delivered --idempotency-key smtp-direct-durable-1)"
direct_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${direct_send}")"
"${repo_dir}/bin/kujo-email" queue recover --now-epoch 300 >/dev/null
"${repo_dir}/bin/kujo-email" queue lease --worker durable-direct --now-epoch 300 --lease-seconds 60 >/dev/null
direct_live_denied="$(KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 "${repo_dir}/bin/kujo-email" queue deliver-direct \
  --message-id "${direct_id}" --worker durable-direct --now-epoch 300 --apply)"
rg -q 'DELIVERY_IP_POOL_PUBLIC_SOURCE_REQUIRED' <<<"${direct_live_denied}"
rg -q '"network_attempted": false' <<<"${direct_live_denied}"
direct_plan="$(KUJO_EMAIL_ALLOW_DIRECT_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-direct \
  --message-id "${direct_id}" --worker durable-direct --now-epoch 300 \
  --mx-host 127.0.0.1 --mx-port "${direct_port}" --server-name localhost \
  --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q 'queue.deliver-direct.plan' <<<"${direct_plan}"
rg -q '"network_attempted": false' <<<"${direct_plan}"
rg -q '"bindable": true' <<<"${direct_plan}"
touch "${fixture_dir}/direct-port.ready"
direct_delivery="$(KUJO_EMAIL_ALLOW_DIRECT_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-direct \
  --message-id "${direct_id}" --worker durable-direct --now-epoch 300 \
  --mx-host 127.0.0.1 --mx-port "${direct_port}" --server-name localhost \
  --ca-pem-path "${fixture_dir}/cert.pem" --apply)"
rg -q '"state": "DELIVERED"' <<<"${direct_delivery}"
rg -q '"action": "complete"' <<<"${direct_delivery}"
rg -q '"secret_material_included": false' <<<"${direct_delivery}"
wait "${fixture_pid}"
fixture_pid=""
rg -q '"commands": \["EHLO", "STARTTLS", "EHLO_TLS", "MAIL_FROM", "RCPT_TO", "DATA", "MESSAGE_DATA", "QUIT"\]' "${fixture_dir}/direct-transcript.json"
direct_trace="$("${repo_dir}/bin/kujo-email" trace "${direct_id}")"
rg -q 'EMAIL_DIRECT_EXECUTION_STARTED' <<<"${direct_trace}"
rg -q 'direct:example.net' <<<"${direct_trace}"

python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/relay-port" \
  --ready-file "${fixture_dir}/relay-port.ready" \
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
touch "${fixture_dir}/relay-port.ready"
relay_out="$(KUJO_EMAIL_RELAY_FIXTURE_CA="${fixture_dir}/cert.pem" \
  KUJO_EMAIL_RELAY_FIXTURE_PORT="${relay_port}" \
  KUJO_EMAIL_RELAY_FIXTURE_WIRE_PATH="${fixture_dir}/relay-wire.eml" \
  KUJO_EMAIL_RELAY_FIXTURE_USERNAME=fixture-user \
  KUJO_EMAIL_RELAY_FIXTURE_PASSWORD=fixture-password \
  "${KUJO_BIN}" run "${repo_dir}/tests/smtp_relay_fixture.kujo")"
relay_exit="$?"
set -e
if [[ "${relay_exit}" -ne 0 ]]; then
  echo "${relay_out}" >&2
  exit "${relay_exit}"
fi
rg -q 'smtp relay fixture: 9 passed' <<<"${relay_out}"
test "$(python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode))[2:])' "${fixture_dir}/relay-wire.eml")" = "600"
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
  --ready-file "${fixture_dir}/durable-relay-port.ready" \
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
"${repo_dir}/bin/kujo-email" queue recover --now-epoch 400 >/dev/null
"${repo_dir}/bin/kujo-email" queue lease --worker durable-relay --now-epoch 400 --lease-seconds 60 >/dev/null
live_denied="$(KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1 "${repo_dir}/bin/kujo-email" queue deliver-relay \
  --message-id "${durable_id}" --worker durable-relay --now-epoch 400 --relay durable-fixture --apply)"
rg -q 'EMAIL_PRODUCTION_READINESS_REQUIRED' <<<"${live_denied}"
rg -q '"network_attempted": false' <<<"${live_denied}"
relay_plan="$(KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-relay \
  --message-id "${durable_id}" --worker durable-relay --now-epoch 400 \
  --relay durable-fixture --ca-pem-path "${fixture_dir}/cert.pem")"
rg -q 'queue.deliver-relay.plan' <<<"${relay_plan}"
rg -q '"network_attempted": false' <<<"${relay_plan}"
touch "${fixture_dir}/durable-relay-port.ready"
relay_delivery="$(KUJO_EMAIL_ALLOW_RELAY_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-relay \
  --message-id "${durable_id}" --worker durable-relay --now-epoch 400 \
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

export KUJO_EMAIL_STATE_DIR="${fixture_dir}/fallback-state"
"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" unsubscribe configure --base-url https://mail.example.com --apply >/dev/null
fallback_unsubscribe_key_out="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/fallback-unsubscribe.secret" --apply)"
fallback_unsubscribe_key_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${fallback_unsubscribe_key_out}")"
"${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${fallback_unsubscribe_key_id}" --now-epoch 500 --apply >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool create --name fallback-pool --ip 127.0.0.1 \
  --domain example.com --kind marketing --criticality normal --priority 1 --apply >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool verify --pool fallback-pool --apply >/dev/null
fallback_dkim="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1)"
fallback_dkim_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${fallback_dkim}")"
"${repo_dir}/bin/kujo-email" key verify --domain example.com --selector k1 --fixture-record "${fallback_dkim_record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector k1 >/dev/null
python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${fixture_dir}/fallback-relay-port" \
  --ready-file "${fixture_dir}/fallback-relay-port.ready" \
  --cert "${fixture_dir}/cert.pem" \
  --key "${fixture_dir}/key.pem" \
  --transcript "${fixture_dir}/fallback-relay-transcript.json" \
  --auth-username fallback-user --auth-password fallback-password &
fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/fallback-relay-port" ]] && break
  sleep 0.05
done
test -s "${fixture_dir}/fallback-relay-port"
fallback_relay_port="$(<"${fixture_dir}/fallback-relay-port")"
fallback_direct_port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
fallback_credential="${fixture_dir}/fallback-relay.json"
printf '%s\n' '{"username":"fallback-user","password":"fallback-password"}' >"${fallback_credential}"
chmod 600 "${fallback_credential}"
"${repo_dir}/bin/kujo-email" relay add --name fallback-relay --host 127.0.0.1 \
  --port "${fallback_relay_port}" --server-name localhost \
  --credential-file "${fallback_credential}" --apply >/dev/null
fallback_send="$("${repo_dir}/bin/kujo-email" send \
  --from news@example.com --to fallback@example.net --kind marketing --consent \
  --subject Fallback --text delivered --idempotency-key smtp-direct-relay-fallback-1)"
fallback_id="$(sed -n 's/.*"message_id": "\([^"]*\)".*/\1/p' <<<"${fallback_send}")"
"${repo_dir}/bin/kujo-email" queue lease --worker fallback-worker --now-epoch 500 --lease-seconds 60 >/dev/null
touch "${fixture_dir}/fallback-relay-port.ready"
fallback_delivery="$(KUJO_EMAIL_ALLOW_DIRECT_DELIVERY_FIXTURE=1 "${repo_dir}/bin/kujo-email" queue deliver-direct \
  --message-id "${fallback_id}" --worker fallback-worker --now-epoch 500 \
  --mx-host 127.0.0.1 --mx-port "${fallback_direct_port}" --server-name localhost \
  --relay fallback-relay --ca-pem-path "${fixture_dir}/cert.pem" --apply)"
rg -q '"route": "direct_then_relay:example.net"' <<<"${fallback_delivery}"
rg -q 'EMAIL_ROUTE_RELAY_FALLBACK' <<<"${fallback_delivery}"
rg -q '"transport": "direct"' <<<"${fallback_delivery}"
rg -q '"transport": "relay"' <<<"${fallback_delivery}"
rg -q '"authenticated": true' <<<"${fallback_delivery}"
rg -q '"state": "DELIVERED"' <<<"${fallback_delivery}"
if rg -q 'fallback-user|fallback-password' <<<"${fallback_delivery}"; then exit 1; fi
wait "${fixture_pid}"
fixture_pid=""
rg -q '"authenticated": true' "${fixture_dir}/fallback-relay-transcript.json"
fallback_trace="$("${repo_dir}/bin/kujo-email" trace "${fallback_id}")"
rg -q 'direct_then_relay:example.net' <<<"${fallback_trace}"

echo "smtp interoperability tests: 78 passed"
