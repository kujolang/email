#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
smtp_pid=""
cleanup() {
  local exit_code="$?"
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  if [[ -n "${smtp_pid}" ]] && kill -0 "${smtp_pid}" 2>/dev/null; then
    kill "${smtp_pid}" 2>/dev/null || true
    wait "${smtp_pid}" 2>/dev/null || true
  fi
  if [[ "${exit_code}" -ne 0 ]]; then
    [[ -s "${fixture_dir}/smtp-server.json" ]] && sed -n '1,120p' "${fixture_dir}/smtp-server.json" >&2
    [[ -s "${fixture_dir}/smtp-server.err" ]] && sed -n '1,120p' "${fixture_dir}/smtp-server.err" >&2
  fi
  rm -rf "${fixture_dir}"
  return "${exit_code}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_ALLOW_INSECURE_WEBHOOK_FIXTURE=1

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
plan_out="$("${repo_dir}/bin/kujo-email" webhook add --name planned --url http://127.0.0.1:9/planned --events email.accepted --secret-output-file "${fixture_dir}/planned.secret")"
rg -q 'webhook.add.plan' <<<"${plan_out}"
test ! -e "${fixture_dir}/planned.secret"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM webhooks;")" = "0"

retry_add="$("${repo_dir}/bin/kujo-email" webhook add --name retry --url http://127.0.0.1:1/retry --events email.accepted --secret-output-file "${fixture_dir}/retry.secret" --apply)"
retry_hook="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["webhook_id"])' <<<"${retry_add}")"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${fixture_dir}/retry.secret")" = "600"
rg -q '"secret_material_included": false' <<<"${retry_add}"

python3 "${repo_dir}/tests/webhook_fixture.py" "${fixture_dir}/retry.secret" "${fixture_dir}/port" "${fixture_dir}/observations.jsonl" &
server_pid="$!"
for _ in $(seq 1 200); do
  [[ -s "${fixture_dir}/port" ]] && break
  kill -0 "${server_pid}" 2>/dev/null
  sleep 0.025
done
port="$(<"${fixture_dir}/port")"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE webhooks SET url='http://127.0.0.1:${port}/retry' WHERE id='${retry_hook}';"

redirect_add="$("${repo_dir}/bin/kujo-email" webhook add --name redirect --url "http://127.0.0.1:${port}/redirect" --events email.accepted --secret-output-file "${fixture_dir}/redirect.secret" --apply)"
redirect_hook="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["webhook_id"])' <<<"${redirect_add}")"
cp "${fixture_dir}/retry.secret" "${fixture_dir}/redirect.secret"
chmod 600 "${fixture_dir}/redirect.secret"
retry_fingerprint="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read().strip()).hexdigest())' "${fixture_dir}/retry.secret")"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE webhooks SET fingerprint='${retry_fingerprint}' WHERE id='${redirect_hook}';"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE signing_keys SET secret_path='${fixture_dir}/redirect.secret',fingerprint='${retry_fingerprint}' WHERE owner_id='${redirect_hook}' AND purpose='webhook' AND state='ACTIVE';"

"${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@example.net --kind transactional --subject Receipt --text Thanks --idempotency-key webhook-1 >/dev/null
retry_delivery="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT id FROM webhook_deliveries WHERE webhook_id='${retry_hook}';")"
redirect_delivery="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT id FROM webhook_deliveries WHERE webhook_id='${redirect_hook}';")"
test -n "${retry_delivery}"
test -n "${redirect_delivery}"

first="$("${repo_dir}/bin/kujo-email" webhook deliver --id "${retry_delivery}" --worker worker-a --now-epoch 1788134400)"
rg -q '"state": "DEFERRED"' <<<"${first}"
rg -q '"status": 503' <<<"${first}"
next_attempt="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["next_attempt_at"])' <<<"${first}")"
second="$("${repo_dir}/bin/kujo-email" webhook deliver --id "${retry_delivery}" --worker worker-b --now-epoch "${next_attempt}")"
rg -q '"state": "DELIVERED"' <<<"${second}"
rg -q '"status": 204' <<<"${second}"
replay="$("${repo_dir}/bin/kujo-email" webhook deliver --id "${retry_delivery}" --worker worker-c --now-epoch "$((next_attempt + 1))")"
rg -q '"idempotent_replay": true' <<<"${replay}"
rg -q '"request_sent": false' <<<"${replay}"

redirect="$("${repo_dir}/bin/kujo-email" webhook deliver --id "${redirect_delivery}" --worker worker-a --now-epoch 1788134400)"
rg -q '"state": "DEAD_LETTER"' <<<"${redirect}"
rg -q '"status": 302' <<<"${redirect}"

inbound_add="$("${repo_dir}/bin/kujo-email" webhook add --name inbound --url "http://127.0.0.1:${port}/inbound" --events email.inbound_parsed --secret-output-file "${fixture_dir}/inbound.secret" --apply)"
inbound_hook="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["webhook_id"])' <<<"${inbound_add}")"
cp "${fixture_dir}/retry.secret" "${fixture_dir}/inbound.secret"
chmod 600 "${fixture_dir}/inbound.secret"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE webhooks SET fingerprint='${retry_fingerprint}' WHERE id='${inbound_hook}';"
sqlite3 "${fixture_dir}/state/email.db" "UPDATE signing_keys SET secret_path='${fixture_dir}/inbound.secret',fingerprint='${retry_fingerprint}' WHERE owner_id='${inbound_hook}' AND purpose='webhook' AND state='ACTIVE';"
smtp_port="$(python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
)"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' -addext 'subjectAltName=DNS:localhost' \
  -keyout "${fixture_dir}/smtp-key.pem" -out "${fixture_dir}/smtp-cert.pem" >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/smtp-key.pem"
KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1 "${repo_dir}/bin/kujo-email" server smtp-inbound \
  --host 127.0.0.1 --port "${smtp_port}" --smtp-host mail.example.com --max-connections 1 \
  --certificate-path "${fixture_dir}/smtp-cert.pem" --private-key-path "${fixture_dir}/smtp-key.pem" \
  --read-timeout-ms 15000 --write-timeout-ms 15000 >"${fixture_dir}/smtp-server.json" 2>"${fixture_dir}/smtp-server.err" &
smtp_pid="$!"
python3 - "${smtp_port}" "${fixture_dir}/smtp-cert.pem" <<'PY'
import smtplib
import ssl
import sys
import time
port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])
for _ in range(400):
    try:
        client = smtplib.SMTP("localhost", port, timeout=15)
        break
    except OSError:
        time.sleep(0.05)
else:
    raise SystemExit("SMTP fixture unavailable")
client.ehlo("sender.example.net")
client.starttls(context=context)
client.ehlo("sender.example.net")
message = "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: sender@remote.test\r\nTo: user@example.com\r\nSubject: routed inbound\r\nContent-Type: text/plain\r\n\r\nbounded body\r\n"
assert client.sendmail("sender@remote.test", ["user@example.com"], message) == {}
client.quit()
PY
wait "${smtp_pid}"
smtp_pid=""
rg -q '"ok": true' "${fixture_dir}/smtp-server.json"
rg -q '"code": "SMTP_FIXTURE_SERVER_COMPLETE"' "${fixture_dir}/smtp-server.json"
inbound_delivery="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT id FROM webhook_deliveries WHERE webhook_id='${inbound_hook}';")"
test -n "${inbound_delivery}"
inbound="$("${repo_dir}/bin/kujo-email" webhook deliver --id "${inbound_delivery}" --worker worker-inbound --now-epoch 1788134400)"
rg -q '"state": "DELIVERED"' <<<"${inbound}"
rg -q '"status": 204' <<<"${inbound}"

ssrf_add="$("${repo_dir}/bin/kujo-email" webhook add --name ssrf --url "https://127.0.0.1:${port}/private" --events email.policy_passed --secret-output-file "${fixture_dir}/ssrf.secret" --apply)"
ssrf_hook="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["webhook_id"])' <<<"${ssrf_add}")"
"${repo_dir}/bin/kujo-email" send --from billing@example.com --to another@example.net --kind transactional --subject Receipt --text Thanks --idempotency-key webhook-2 >/dev/null
ssrf_delivery="$(sqlite3 "${fixture_dir}/state/email.db" "SELECT id FROM webhook_deliveries WHERE webhook_id='${ssrf_hook}';")"
ssrf="$(KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 "${repo_dir}/bin/kujo-email" webhook deliver --id "${ssrf_delivery}" --worker worker-a --now-epoch 1788134400)"
rg -q '"transport_error": true' <<<"${ssrf}"
rg -q '"status": 0' <<<"${ssrf}"
rg -q '"state": "DEAD_LETTER"' <<<"${ssrf}"
rg -q 'EMAIL_WEBHOOK_DESTINATION_POLICY_BLOCKED' <<<"${ssrf}"

python3 - "${fixture_dir}/observations.jsonl" <<'PY'
import json
import pathlib
import sys
rows = [json.loads(line) for line in pathlib.Path(sys.argv[1]).read_text().splitlines()]
assert len(rows) == 4, rows
assert [row["path"] for row in rows] == ["/retry", "/retry", "/redirect", "/inbound"]
assert all(row["signature_valid"] for row in rows)
assert all(row["body_size"] < 2048 for row in rows)
assert len({row["delivery_id"] for row in rows[:2]}) == 1
PY

test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM webhook_deliveries WHERE state='DELIVERED';")" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM webhook_deliveries WHERE state='DEAD_LETTER';")" = "2"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM webhook_deliveries WHERE state='DEAD_LETTER' AND last_status=0;")" = "1"

echo "webhook integration tests: 32 passed"
