#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
api_dir="$(mktemp -d)"
server_pid=""
smtp_fixture_pid=""
cleanup() {
  if [[ -n "${smtp_fixture_pid}" ]] && kill -0 "${smtp_fixture_pid}" 2>/dev/null; then
    kill "${smtp_fixture_pid}" 2>/dev/null || true
    wait "${smtp_fixture_pid}" 2>/dev/null || true
  fi
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  rm -rf "${api_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${api_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1
export KUJO_EMAIL_ALLOW_FIXTURE_DELIVERY=1

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" init tenant-b.example --tenant tenant-b >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool create --name api-transactional --ip 127.0.0.1 --domain example.com --kind transactional --criticality normal --priority 1 --apply >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool verify --pool api-transactional --apply >/dev/null
dkim_out="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector api1)"
dkim_record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim_out}")"
"${repo_dir}/bin/kujo-email" key verify --domain example.com --selector api1 --fixture-record "${dkim_record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector api1 >/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost \
  -addext subjectAltName=DNS:localhost -keyout "${api_dir}/smtp-key.pem" \
  -out "${api_dir}/smtp-cert.pem" >/dev/null 2>&1

port="$(python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
)"
export KUJO_EMAIL_ALLOW_INSECURE_UNSUBSCRIBE_FIXTURE=1
"${repo_dir}/bin/kujo-email" unsubscribe configure --base-url "http://127.0.0.1:${port}" --apply >/dev/null
unsubscribe_key_out="$("${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${api_dir}/unsubscribe.secret" --apply)"
unsubscribe_key_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${unsubscribe_key_out}")"
"${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${unsubscribe_key_id}" --now-epoch 100 --apply >/dev/null

primary_out="$("${repo_dir}/bin/kujo-email" credential create \
  --name api-primary \
  --scopes email:send:transactional,email:send:marketing,email:message:read-own,email:suppression:check,email:ip-pool:override,email:blob:write \
  --secret-output-file "${api_dir}/primary.secret" --apply)"
primary_id="$(sed -n 's/.*"credential_id": "\([^"]*\)".*/\1/p' <<<"${primary_out}")"
primary_secret="$(<"${api_dir}/primary.secret")"

limited_out="$("${repo_dir}/bin/kujo-email" credential create \
  --name api-limited --scopes email:suppression:check \
  --secret-output-file "${api_dir}/limited.secret" --apply)"
limited_secret="$(<"${api_dir}/limited.secret")"

send_only_out="$("${repo_dir}/bin/kujo-email" credential create \
  --name api-send-only --scopes email:send:transactional \
  --secret-output-file "${api_dir}/send-only.secret" --apply)"
send_only_secret="$(<"${api_dir}/send-only.secret")"

admin_out="$("${repo_dir}/bin/kujo-email" credential create \
  --name api-suppression-admin --scopes email:suppression:remove \
  --secret-output-file "${api_dir}/admin.secret" --apply)"
admin_id="$(sed -n 's/.*"credential_id": "\([^"]*\)".*/\1/p' <<<"${admin_out}")"
admin_secret="$(<"${api_dir}/admin.secret")"

tenant_b_out="$("${repo_dir}/bin/kujo-email" credential create \
  --tenant tenant-b --name api-tenant-b --scopes email:send:transactional,email:blob:write \
  --secret-output-file "${api_dir}/tenant-b.secret" --apply)"
rg -q '"tenant_id": "tenant-b"' <<<"${tenant_b_out}"
tenant_b_secret="$(<"${api_dir}/tenant-b.secret")"

"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port}" \
  >"${api_dir}/server.log" 2>&1 &
server_pid="$!"

for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${port}/health" >"${api_dir}/health.json" 2>/dev/null; then break; fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then
    sed -n '1,160p' "${api_dir}/server.log"
    exit 1
  fi
  sleep 0.05
done
rg -q '"status":"ok"|"status": "ok"' "${api_dir}/health.json"

message_json='{"kind":"transactional","from":"billing@example.com","to":["customer@example.net"],"subject":"Receipt","text":"Thanks"}'
unauthorized_status="$(curl --silent --output "${api_dir}/unauthorized.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/json' -H 'Idempotency-Key: api-unauthorized' \
  --data "${message_json}" "http://127.0.0.1:${port}/v1/messages")"
test "${unauthorized_status}" = "401"
rg -q 'EMAIL_AUTH_REQUIRED' "${api_dir}/unauthorized.json"

send_status="$(curl --silent --output "${api_dir}/send.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-order-1' -H 'X-Request-Id: request-api-1' \
  --data "${message_json}" "http://127.0.0.1:${port}/v1/messages")"
test "${send_status}" = "202"
rg -q '"schema":"dev.kujolang.email.api.v1"|"schema": "dev.kujolang.email.api.v1"' "${api_dir}/send.json"
rg -q '"request_id":"request-api-1"|"request_id": "request-api-1"' "${api_dir}/send.json"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <"${api_dir}/send.json")"

replay_status="$(curl --silent --output "${api_dir}/replay.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-order-1' --data "${message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/replay.json"

conflict_status="$(curl --silent --output "${api_dir}/idempotency-conflict.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-order-1' \
  --data '{"kind":"transactional","from":"billing@example.com","to":["customer@example.net"],"subject":"Changed","text":"Different payload"}' \
  "http://127.0.0.1:${port}/v1/messages")"
test "${conflict_status}" = "409"
rg -q 'EMAIL_IDEMPOTENCY_CONFLICT' "${api_dir}/idempotency-conflict.json"

trace_status="$(curl --silent --output "${api_dir}/trace.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" \
  "http://127.0.0.1:${port}/v1/messages/${message_id}/trace")"
test "${trace_status}" = "200"
rg -q '"body_included":false|"body_included": false' "${api_dir}/trace.json"

full_message_json='{"kind":"transactional","from":"billing@example.com","to":["to@example.net","duplicate@example.net"],"cc":["cc@example.org","duplicate@example.net"],"bcc":["bcc@example.edu"],"reply_to":"help@example.com","subject":"Complete shape","text":"Plain body","html":"<p>HTML body</p>","headers":[{"name":"X-Order-ID","value":"order-full"}],"attachments":[{"filename":"receipt.txt","content_type":"text/plain","content_base64":"cmVjZWlwdA=="}],"tags":{"purpose":"contract"},"metadata":{"order_id":"full-1"},"scheduled_epoch":1000,"ip_pool":"api-transactional"}'
override_denied_status="$(curl --silent --output "${api_dir}/override-denied.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${send_only_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-full-denied' --data "${full_message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${override_denied_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${api_dir}/override-denied.json"

full_status="$(curl --silent --output "${api_dir}/full.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-full-1' --data "${full_message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
if [[ "${full_status}" != "202" ]]; then
  sed -n '1,160p' "${api_dir}/full.json"
  sed -n '1,240p' "${api_dir}/server.log"
  exit 1
fi
full_id="$(python3 -c 'import json,sys; data=json.load(sys.stdin)["data"]["result"]; assert data["recipient_count"] == 4; print(data["message_id"])' <"${api_dir}/full.json")"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM messages WHERE submission_id='${full_id}';")" = "4"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM queue q JOIN messages m ON m.id=q.message_id WHERE m.submission_id='${full_id}' AND q.state='QUEUED' AND q.next_attempt_at=1000;")" = "4"

"${repo_dir}/bin/kujo-email" queue cancel --message-id "${message_id}" --reason fixture-focus --apply >/dev/null
while IFS= read -r visible_id; do
  "${repo_dir}/bin/kujo-email" queue cancel --message-id "${visible_id}" --reason fixture-focus --apply >/dev/null
done < <(sqlite3 "${api_dir}/state/email.db" "SELECT id FROM messages WHERE submission_id='${full_id}' AND recipient_type!='bcc' ORDER BY id;")
bcc_id="$(sqlite3 "${api_dir}/state/email.db" "SELECT id FROM messages WHERE submission_id='${full_id}' AND recipient_type='bcc';")"
python3 "${repo_dir}/tests/smtp_fixture.py" \
  --port-file "${api_dir}/smtp-port" --cert "${api_dir}/smtp-cert.pem" \
  --key "${api_dir}/smtp-key.pem" --transcript "${api_dir}/smtp-transcript.json" &
smtp_fixture_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${api_dir}/smtp-port" ]] && break
  sleep 0.05
done
test -s "${api_dir}/smtp-port"
smtp_port="$(<"${api_dir}/smtp-port")"
lease_out="$("${repo_dir}/bin/kujo-email" queue lease --worker api-full-delivery --now-epoch 1000 --lease-seconds 60)"
rg -q "${bcc_id}" <<<"${lease_out}"
delivery_out="$("${repo_dir}/bin/kujo-email" queue deliver-fixture \
  --message-id "${bcc_id}" --worker api-full-delivery --now-epoch 1000 \
  --host 127.0.0.1 --port "${smtp_port}" --server-name localhost \
  --ca-pem-path "${api_dir}/smtp-cert.pem")"
rg -q '"ok": true' <<<"${delivery_out}"
wait "${smtp_fixture_pid}"
smtp_fixture_pid=""
python3 - "${api_dir}/smtp-transcript.json" <<'PY'
import json, sys
from email.utils import getaddresses
data = json.load(open(sys.argv[1], encoding="utf-8"))
assert data["envelope_to"] == "bcc@example.edu"
assert [address for _, address in getaddresses([data["to_header"]])] == ["to@example.net", "duplicate@example.net"], data
assert [address for _, address in getaddresses([data["cc_header"]])] == ["cc@example.org"], data
assert data["bcc_header_present"] is False
assert data["attachment_hashes"] == ["6f32860910ca0fb2a20c7fda143666b09dbf8db5238195c90a586fb542ff0cad"]
PY
wire_path="$(sqlite3 "${api_dir}/state/email.db" "SELECT wire_path FROM messages WHERE id='${bcc_id}';")"
private_key_path="$(sqlite3 "${api_dir}/state/email.db" "SELECT private_key_path FROM dkim_keys WHERE domain='example.com' AND selector='api1';")"
openssl pkey -in "${private_key_path}" -pubout -out "${api_dir}/dkim-public.pem" >/dev/null 2>&1
python3 - "${wire_path}" "${api_dir}/dkim-input.bin" "${api_dir}/dkim-signature.bin" <<'PY'
import base64, hashlib, re, sys

wire = open(sys.argv[1], "rb").read()
headers_raw, transfer_body = wire.split(b"\r\n\r\n", 1)
assert transfer_body.endswith(b".\r\n")
body = transfer_body[:-3]
body = b"\r\n".join(line[1:] if line.startswith(b"..") else line for line in body.split(b"\r\n"))
lines = headers_raw.split(b"\r\n")
fields = []
for line in lines:
    if line.startswith((b" ", b"\t")):
        assert fields, "header continuation without a field"
        fields[-1] += b"\r\n" + line
    else:
        assert b":" in line, line
        fields.append(line)
headers = []
for line in fields:
    name, value = line.split(b":", 1)
    headers.append((name.decode("ascii"), value.lstrip().decode("ascii")))
dkim_value = next(value for name, value in headers if name.lower() == "dkim-signature")
tags = dict(part.strip().split("=", 1) for part in dkim_value.split(";") if "=" in part)

canonical_lines = [re.sub(br"[ \t]+$", b"", re.sub(br"[ \t]+", b" ", line)) for line in body.replace(b"\r\n", b"\n").split(b"\n")]
while canonical_lines and canonical_lines[-1] == b"":
    canonical_lines.pop()
canonical_body = b"\r\n".join(canonical_lines) + (b"\r\n" if canonical_lines else b"")
assert base64.b64encode(hashlib.sha256(canonical_body).digest()).decode() == tags["bh"]

def relaxed(name, value, terminate=True):
    value = re.sub(r"\r\n[ \t]+", " ", value)
    value = re.sub(r"[ \t]+", " ", value.strip())
    result = f"{name.lower()}:{value}".encode("ascii")
    return result + (b"\r\n" if terminate else b"")

selected = []
used = set()
for wanted in tags["h"].split(":"):
    for index in range(len(headers) - 1, -1, -1):
        if index not in used and headers[index][0].lower() == wanted.lower():
            selected.append(relaxed(*headers[index]))
            used.add(index)
            break
unsigned_dkim = re.sub(r"\bb=[^;]*", "b=", dkim_value)
signing_input = b"".join(selected) + relaxed("DKIM-Signature", unsigned_dkim, terminate=False)
open(sys.argv[2], "wb").write(signing_input)
open(sys.argv[3], "wb").write(base64.b64decode(tags["b"], validate=True))
PY
openssl dgst -sha256 -verify "${api_dir}/dkim-public.pem" \
  -signature "${api_dir}/dkim-signature.bin" "${api_dir}/dkim-input.bin" >/dev/null
"${repo_dir}/bin/kujo-email" queue apply-result --message-id "${bcc_id}" \
  --worker api-full-delivery --status-code 250 --enhanced-code 2.0.0 --now-epoch 1000 >/dev/null
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT state FROM messages WHERE id='${bcc_id}';")" = "DELIVERED"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM message_blobs WHERE submission_id='${full_id}';")" = "3"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM messages WHERE submission_id='${full_id}' AND recipient_type='bcc';")" = "1"
while IFS= read -r blob_path; do
  test "$(python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode))[2:])' "${blob_path}")" = "600"
done < <(sqlite3 "${api_dir}/state/email.db" "SELECT path FROM message_blobs WHERE submission_id='${full_id}' ORDER BY kind,ordinal;")
full_replay_status="$(curl --silent --output "${api_dir}/full-replay.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-full-1' --data "${full_message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${full_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/full-replay.json"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM messages WHERE submission_id='${full_id}';")" = "4"

denied_status="$(curl --silent --output "${api_dir}/scope-denied.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${limited_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-denied-1' --data "${message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${denied_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${api_dir}/scope-denied.json"

unknown_status="$(curl --silent --output "${api_dir}/unknown-field.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-unknown-1' --data '{"kind":"transactional","from":"billing@example.com","to":["customer@example.net"],"subject":"Receipt","unknown":true}' \
  "http://127.0.0.1:${port}/v1/messages")"
test "${unknown_status}" = "422"
rg -q 'EMAIL_SUBMISSION_FIELD_UNKNOWN' "${api_dir}/unknown-field.json"

content_type_status="$(curl --silent --output "${api_dir}/content-type.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: text/plain' \
  -H 'Idempotency-Key: api-content-type-1' --data "${message_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${content_type_status}" = "415"
rg -q 'EMAIL_REQUEST_CONTENT_TYPE_REQUIRED' "${api_dir}/content-type.json"

python3 - "${api_dir}/oversized.bin" <<'PY'
import pathlib
import sys
pathlib.Path(sys.argv[1]).write_bytes(b"x" * (8 * 1024 * 1024 + 1))
PY
oversized_status="$(curl --silent --output "${api_dir}/oversized.txt" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data-binary "@${api_dir}/oversized.bin" "http://127.0.0.1:${port}/v1/messages")"
test "${oversized_status}" = "413"
rg -q 'Payload Too Large' "${api_dir}/oversized.txt"

upload_scope_status="$(curl --silent --output "${api_dir}/upload-scope-denied.json" --write-out '%{http_code}' \
  -X PUT -H "Authorization: Bearer ${limited_secret}" -H 'Content-Type: application/octet-stream' \
  -H 'X-Kujo-Filename: large.bin' -H 'Idempotency-Key: upload-scope-denied' \
  --data-binary "@${api_dir}/oversized.bin" "http://127.0.0.1:${port}/v1/blobs")"
test "${upload_scope_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${api_dir}/upload-scope-denied.json"
test "$(find "${api_dir}/state/http-upload-spool" -type f | wc -l | tr -d ' ')" = "0"

upload_status="$(curl --silent --output "${api_dir}/upload.json" --write-out '%{http_code}' \
  -X PUT -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/octet-stream' \
  -H 'X-Kujo-Filename: large.bin' -H 'Idempotency-Key: upload-large-1' -H 'X-Request-Id: request-upload-1' \
  --data-binary "@${api_dir}/oversized.bin" "http://127.0.0.1:${port}/v1/blobs")"
if [[ "${upload_status}" != "201" ]]; then
  sed -n '1,120p' "${api_dir}/upload.json"
  sed -n '1,240p' "${api_dir}/server.log"
  exit 1
fi
test "${upload_status}" = "201"
upload_id="$(python3 -c 'import json,sys; value=json.load(sys.stdin)["data"]["result"]; assert value["size"] > 8*1024*1024 and value["content_included"] is False; print(value["upload_id"])' <"${api_dir}/upload.json")"
upload_sha="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "${api_dir}/oversized.bin")"
rg -q 'request-upload-1' "${api_dir}/upload.json"
python3 -c 'import json,jsonschema,sys; payload=json.load(open(sys.argv[1]))["data"]["result"]; schema=json.load(open(sys.argv[2])); jsonschema.validate(payload,schema)' "${api_dir}/upload.json" "${repo_dir}/schemas/blob-upload.schema.json"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT state FROM uploaded_blobs WHERE id='${upload_id}';")" = "AVAILABLE"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT sha256 FROM uploaded_blobs WHERE id='${upload_id}';")" = "${upload_sha}"
test "$(find "${api_dir}/state/http-upload-spool" -type f | wc -l | tr -d ' ')" = "0"

printf 'tenant-b-content' >"${api_dir}/different-upload.bin"
tenant_b_upload_status="$(curl --silent --output "${api_dir}/tenant-b-upload.json" --write-out '%{http_code}' \
  -X PUT -H "Authorization: Bearer ${tenant_b_secret}" -H 'Content-Type: application/octet-stream' \
  -H 'X-Kujo-Filename: tenant-b.bin' -H 'Idempotency-Key: upload-large-1' \
  --data-binary "@${api_dir}/different-upload.bin" "http://127.0.0.1:${port}/v1/blobs")"
test "${tenant_b_upload_status}" = "201"
tenant_b_upload_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["upload_id"])' <"${api_dir}/tenant-b-upload.json")"
test "${tenant_b_upload_id}" != "${upload_id}"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT tenant_id FROM uploaded_blobs WHERE id='${tenant_b_upload_id}';")" = "tenant-b"

python3 - "${upload_id}" "${api_dir}/tenant-b-cross-upload-message.json" <<'PY'
import json, pathlib, sys
pathlib.Path(sys.argv[2]).write_text(json.dumps({
    "kind": "transactional", "from": "app@tenant-b.example", "to": ["recipient@example.net"],
    "subject": "Cross-tenant denial", "text": "Attached",
    "attachments": [{"upload_id": sys.argv[1]}],
}, sort_keys=True), encoding="utf-8")
PY
tenant_b_cross_status="$(curl --silent --output "${api_dir}/tenant-b-cross-upload.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${tenant_b_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: tenant-b-cross-upload' --data-binary "@${api_dir}/tenant-b-cross-upload-message.json" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${tenant_b_cross_status}" = "422"
rg -q 'EMAIL_MESSAGE_ATTACHMENT_UPLOAD_UNAVAILABLE' "${api_dir}/tenant-b-cross-upload.json"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT state FROM uploaded_blobs WHERE id='${upload_id}';")" = "AVAILABLE"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM message_submissions WHERE tenant_id='tenant-b' AND idempotency_key='tenant-b-cross-upload';")" = "0"

python3 - "${tenant_b_upload_id}" "${api_dir}/tenant-a-cross-upload-message.json" <<'PY'
import json, pathlib, sys
pathlib.Path(sys.argv[2]).write_text(json.dumps({
    "kind": "transactional", "from": "billing@example.com", "to": ["recipient@example.net"],
    "subject": "Cross-tenant denial", "text": "Attached",
    "attachments": [{"upload_id": sys.argv[1]}],
}, sort_keys=True), encoding="utf-8")
PY
tenant_a_cross_status="$(curl --silent --output "${api_dir}/tenant-a-cross-upload.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: tenant-a-cross-upload' --data-binary "@${api_dir}/tenant-a-cross-upload-message.json" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${tenant_a_cross_status}" = "422"
rg -q 'EMAIL_MESSAGE_ATTACHMENT_UPLOAD_UNAVAILABLE' "${api_dir}/tenant-a-cross-upload.json"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT state FROM uploaded_blobs WHERE id='${tenant_b_upload_id}';")" = "AVAILABLE"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM message_submissions WHERE tenant_id='default' AND idempotency_key='tenant-a-cross-upload';")" = "0"

upload_replay_status="$(curl --silent --output "${api_dir}/upload-replay.json" --write-out '%{http_code}' \
  -X PUT -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/octet-stream' \
  -H 'X-Kujo-Filename: large.bin' -H 'Idempotency-Key: upload-large-1' \
  --data-binary "@${api_dir}/oversized.bin" "http://127.0.0.1:${port}/v1/blobs")"
test "${upload_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/upload-replay.json"
python3 -c 'import json,jsonschema,sys; payload=json.load(open(sys.argv[1]))["data"]["result"]; schema=json.load(open(sys.argv[2])); jsonschema.validate(payload,schema)' "${api_dir}/upload-replay.json" "${repo_dir}/schemas/blob-upload.schema.json"

printf 'different' >"${api_dir}/different-upload.bin"
upload_conflict_status="$(curl --silent --output "${api_dir}/upload-conflict.json" --write-out '%{http_code}' \
  -X PUT -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/octet-stream' \
  -H 'X-Kujo-Filename: large.bin' -H 'Idempotency-Key: upload-large-1' \
  --data-binary "@${api_dir}/different-upload.bin" "http://127.0.0.1:${port}/v1/blobs")"
test "${upload_conflict_status}" = "409"
rg -q 'EMAIL_BLOB_IDEMPOTENCY_CONFLICT' "${api_dir}/upload-conflict.json"

python3 - "${upload_id}" "${api_dir}/upload-message.json" <<'PY'
import json, pathlib, sys
pathlib.Path(sys.argv[2]).write_text(json.dumps({
    "kind": "transactional", "from": "billing@example.com", "to": ["large@example.net"],
    "subject": "Large attachment", "text": "Attached",
    "attachments": [{"upload_id": sys.argv[1]}],
}, sort_keys=True), encoding="utf-8")
PY
upload_send_status="$(curl --silent --output "${api_dir}/upload-send.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: upload-message-1' --data-binary "@${api_dir}/upload-message.json" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${upload_send_status}" = "202"
upload_message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <"${api_dir}/upload-send.json")"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT state || ':' || submission_id FROM uploaded_blobs WHERE id='${upload_id}';")" = "CONSUMED:${upload_message_id}"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT size FROM message_blobs WHERE submission_id='${upload_message_id}' AND kind='attachment';")" = "8388609"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT sha256 FROM message_blobs WHERE submission_id='${upload_message_id}' AND kind='attachment';")" = "${upload_sha}"

upload_reuse_status="$(curl --silent --output "${api_dir}/upload-reuse.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: upload-message-2' --data-binary "@${api_dir}/upload-message.json" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${upload_reuse_status}" = "422"
rg -q 'EMAIL_MESSAGE_ATTACHMENT_UPLOAD_UNAVAILABLE' "${api_dir}/upload-reuse.json"

marketing_json='{"kind":"marketing","from":"news@example.com","to":["subscriber@example.net"],"subject":"News","text":"Update","consent_ref":"list:customers"}'
marketing_status="$(curl --silent --output "${api_dir}/marketing.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: api-campaign-1' --data "${marketing_json}" \
  "http://127.0.0.1:${port}/v1/messages")"
test "${marketing_status}" = "202"
rg -q '"one_click_unsubscribe":true|"one_click_unsubscribe": true' "${api_dir}/marketing.json"
rg -q '"visible_unsubscribe":true|"visible_unsubscribe": true' "${api_dir}/marketing.json"
marketing_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <"${api_dir}/marketing.json")"
visible_body="$(sqlite3 "${api_dir}/state/email.db" "SELECT text_body FROM messages WHERE id='${marketing_id}';")"
rg -q '^Update' <<<"${visible_body}"
rg -q "Unsubscribe: http://127.0.0.1:${port}/v1/unsubscribe/" <<<"${visible_body}"
unsubscribe_token="$(sed -n "s#^Unsubscribe: http://127.0.0.1:${port}/v1/unsubscribe/\\([0-9a-f]\\{64\\}\\)\$#\\1#p" <<<"${visible_body}")"
test "${#unsubscribe_token}" = "64"
bad_unsubscribe_status="$(curl --silent --output "${api_dir}/unsubscribe-bad.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/x-www-form-urlencoded' --data 'wrong=value' \
  "http://127.0.0.1:${port}/v1/unsubscribe/${unsubscribe_token}")"
test "${bad_unsubscribe_status}" = "400"
rg -q 'EMAIL_UNSUBSCRIBE_BODY_INVALID' "${api_dir}/unsubscribe-bad.json"
unsubscribe_status="$(curl --silent --output "${api_dir}/unsubscribe.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/x-www-form-urlencoded' --data 'List-Unsubscribe=One-Click' \
  "http://127.0.0.1:${port}/v1/unsubscribe/${unsubscribe_token}")"
test "${unsubscribe_status}" = "200"
rg -q '"state":"SUPPRESSED"|"state": "SUPPRESSED"' "${api_dir}/unsubscribe.json"
replay_unsubscribe_status="$(curl --silent --output "${api_dir}/unsubscribe-replay.json" --write-out '%{http_code}' \
  -H 'Content-Type: application/x-www-form-urlencoded' --data 'List-Unsubscribe=One-Click' \
  "http://127.0.0.1:${port}/v1/unsubscribe/${unsubscribe_token}")"
test "${replay_unsubscribe_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/unsubscribe-replay.json"
curl --silent --fail -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net"}' "http://127.0.0.1:${port}/v1/suppressions/check" >"${api_dir}/unsubscribe-suppression.json"
rg -q 'EMAIL_SUPPRESSED_UNSUBSCRIBE' "${api_dir}/unsubscribe-suppression.json"
curl --silent --fail -H "Authorization: Bearer ${primary_secret}" \
  "http://127.0.0.1:${port}/v1/messages/${marketing_id}/trace" >"${api_dir}/unsubscribe-trace.json"
rg -q 'email.unsubscribed' "${api_dir}/unsubscribe-trace.json"

remove_denied_status="$(curl --silent --output "${api_dir}/remove-denied.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net","audit_reason":"verified re-consent"}' \
  "http://127.0.0.1:${port}/v1/suppressions/remove")"
test "${remove_denied_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${api_dir}/remove-denied.json"
invalid_remove_status="$(curl --silent --output "${api_dir}/invalid-remove.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${admin_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"not-a-mailbox","audit_reason":"verified re-consent"}' \
  "http://127.0.0.1:${port}/v1/suppressions/remove")"
test "${invalid_remove_status}" = "422"
rg -q 'EMAIL_SUPPRESSION_REMOVE_INPUT_INVALID' "${api_dir}/invalid-remove.json"
remove_status="$(curl --silent --output "${api_dir}/remove.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${admin_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net","audit_reason":"verified re-consent"}' \
  "http://127.0.0.1:${port}/v1/suppressions/remove")"
test "${remove_status}" = "200"
rg -q '"audit_recorded":true|"audit_recorded": true' "${api_dir}/remove.json"
rg -q '"removed":true|"removed": true' "${api_dir}/remove.json"
test "$(sqlite3 "${api_dir}/state/email.db" "SELECT COUNT(*) FROM audit_records WHERE actor_credential_id='${admin_id}' AND action='suppression.remove' AND target_id='subscriber@example.net' AND reason='verified re-consent';")" = "1"
curl --silent --fail -H "Authorization: Bearer ${primary_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net"}' "http://127.0.0.1:${port}/v1/suppressions/check" >"${api_dir}/removed-check.json"
rg -q 'EMAIL_SUPPRESSION_CLEAR' "${api_dir}/removed-check.json"
remove_replay_status="$(curl --silent --output "${api_dir}/remove-replay.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${admin_secret}" -H 'Content-Type: application/json' \
  --data '{"recipient":"subscriber@example.net","audit_reason":"verified re-consent"}' \
  "http://127.0.0.1:${port}/v1/suppressions/remove")"
test "${remove_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${api_dir}/remove-replay.json"
test "$(sqlite3 "${api_dir}/state/email.db" 'SELECT COUNT(*) FROM audit_records;')" = "1"

"${repo_dir}/bin/kujo-email" credential revoke --id "${primary_id}" \
  --audit-reason api-test-complete --apply >/dev/null
revoked_status="$(curl --silent --output "${api_dir}/revoked.json" --write-out '%{http_code}' \
  -H "Authorization: Bearer ${primary_secret}" \
  "http://127.0.0.1:${port}/v1/messages/${message_id}/trace")"
test "${revoked_status}" = "401"
rg -q 'EMAIL_AUTH_REVOKED' "${api_dir}/revoked.json"

echo "api integration tests: 102 passed"
