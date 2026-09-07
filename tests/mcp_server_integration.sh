#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
api_pid=""
mcp_pid=""
cleanup() {
  if [[ -n "${mcp_pid}" ]] && kill -0 "${mcp_pid}" 2>/dev/null; then kill "${mcp_pid}" 2>/dev/null || true; wait "${mcp_pid}" 2>/dev/null || true; fi
  if [[ -n "${api_pid}" ]] && kill -0 "${api_pid}" 2>/dev/null; then kill "${api_pid}" 2>/dev/null || true; wait "${api_pid}" 2>/dev/null || true; fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-04T20:30:00Z"

free_port() {
  python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
}

rpc() {
  curl --silent --show-error -H 'Content-Type: application/json' --data "$1" "http://127.0.0.1:${mcp_port}/mcp/v1/$2"
}

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" init tenant-b.example --tenant tenant-b >/dev/null
"${repo_dir}/bin/kujo-email" suppression add --recipient blocked@example.net --reason complaint >/dev/null
"${repo_dir}/bin/kujo-email" credential create --name mcp-agent \
  --scopes email:send:transactional,email:message:read-own,email:suppression:check,email:domain:read,email:reputation:read,email:queue:read,email:events:read,email:dns:read,email:doctor:read \
  --secret-output-file "${fixture_dir}/mcp.secret" --apply >/dev/null
"${repo_dir}/bin/kujo-email" credential create --tenant tenant-b --name tenant-b-api \
  --scopes email:send:transactional,email:message:read-own \
  --secret-output-file "${fixture_dir}/tenant-b.secret" --apply >/dev/null

self_check="$("${repo_dir}/bin/kujo-email-mcp" --self-check)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["ok"] and d["tool_count"] == 10 and not d["network_started"]' <<<"${self_check}"

set +e
"${repo_dir}/bin/kujo-email-mcp" --host 0.0.0.0 --credential-file "${fixture_dir}/mcp.secret" >"${fixture_dir}/public-bind.json" 2>&1
public_status=$?
set -e
test "${public_status}" = "2"
rg -q 'EMAIL_MCP_SERVER_CONFIG_INVALID' "${fixture_dir}/public-bind.json"

cp "${fixture_dir}/mcp.secret" "${fixture_dir}/unsafe.secret"
chmod 644 "${fixture_dir}/unsafe.secret"
set +e
"${repo_dir}/bin/kujo-email-mcp" --credential-file "${fixture_dir}/unsafe.secret" >"${fixture_dir}/unsafe.json" 2>&1
unsafe_status=$?
set -e
test "${unsafe_status}" = "2"
rg -q 'EMAIL_MCP_CREDENTIAL_FILE_UNSAFE' "${fixture_dir}/unsafe.json"

printf 'em_cred_missing_separator_12345' >"${fixture_dir}/invalid.secret"
chmod 600 "${fixture_dir}/invalid.secret"
if "${repo_dir}/bin/kujo-email-mcp" --credential-file "${fixture_dir}/invalid.secret" >"${fixture_dir}/invalid.json" 2>&1; then exit 1; fi
rg -q 'EMAIL_MCP_CREDENTIAL_FILE_INVALID' "${fixture_dir}/invalid.json"

api_port="$(free_port)"
mcp_port="$(free_port)"
"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${api_port}" >"${fixture_dir}/api.log" 2>&1 &
api_pid="$!"
for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${api_port}/health" >/dev/null 2>&1; then break; fi
  kill -0 "${api_pid}" 2>/dev/null || { sed -n '1,120p' "${fixture_dir}/api.log"; exit 1; }
  sleep 0.05
done

"${repo_dir}/bin/kujo-email-mcp" --host 127.0.0.1 --port "${mcp_port}" \
  --api-base-url "http://127.0.0.1:${api_port}" --credential-file "${fixture_dir}/mcp.secret" \
  >"${fixture_dir}/mcp.log" 2>&1 &
mcp_pid="$!"
for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${mcp_port}/mcp/v1/health" >"${fixture_dir}/health.json" 2>/dev/null; then break; fi
  kill -0 "${mcp_pid}" 2>/dev/null || { sed -n '1,160p' "${fixture_dir}/mcp.log"; exit 1; }
  sleep 0.05
done
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["status"] == "READY" and d["tool_count"] == 10 and not d["secret_material_included"]' <"${fixture_dir}/health.json"

tools="$(rpc '{"jsonrpc":"2.0","id":"list-1","params":{}}' tools/list)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["id"] == "list-1"; t=d["result"]["tools"]; assert len(t) == 10; assert [x["name"] for x in t][-7:] == ["email.domain.list","email.domain.health","email.reputation.get","email.queue.status","email.events.query","email.dns.plan","email.doctor"]; assert all(x["requiredScope"].startswith("email:") for x in t)' <<<"${tools}"

send_call='{"jsonrpc":"2.0","id":"send-1","params":{"name":"email.send","arguments":{"idempotency_key":"mcp-order-1","kind":"transactional","from":"billing@example.com","to":["customer@example.net"],"subject":"MCP receipt","text":"Thanks"}}}'
python3 -c 'import json,sys; tools=json.load(sys.stdin)["result"]["tools"]; send=next(t for t in tools if t["name"]=="email.send"); assert send["inputSchema"]["properties"]["kind"]["enum"] == ["transactional","notification","subscription","marketing","critical_transactional"]' <<<"${tools}"
unsafe_trace="$(rpc '{"jsonrpc":"2.0","id":"unsafe-trace","params":{"name":"email.message.trace","arguments":{"message_id":"em_msg_x/../../queue/status?ignored="}}}' tools/call)"
python3 -c 'import json,sys; assert json.load(sys.stdin)["error"]["data"]["code"] == "EMAIL_MCP_MESSAGE_ID_INVALID"' <<<"${unsafe_trace}"
send="$(rpc "${send_call}" tools/call)"
message_id="$(python3 -c 'import json,sys; d=json.load(sys.stdin); r=d["result"]; assert r["schema"] == "dev.kujolang.email.mcp-tool-result.v1" and r["status"] == 202; print(r["response"]["data"]["result"]["message_id"])' <<<"${send}")"

replay="$(rpc "${send_call}" tools/call)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["result"]["status"] == 200; assert d["result"]["response"]["data"]["result"]["idempotent_replay"]' <<<"${replay}"

trace="$(rpc "{\"jsonrpc\":\"2.0\",\"id\":\"trace-1\",\"params\":{\"name\":\"email.message.trace\",\"arguments\":{\"message_id\":\"${message_id}\"}}}" tools/call)"
python3 -c 'import json,sys; d=json.load(sys.stdin); r=d["result"]["response"]["data"]["result"]; assert not r["body_included"] and len(r["events"]) >= 3' <<<"${trace}"

domains="$(rpc '{"jsonrpc":"2.0","id":"domains-1","params":{"name":"email.domain.list","arguments":{}}}' tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert [d["domain"] for d in r["domains"]] == ["example.com"]; assert not r["secret_material_included"]' <<<"${domains}"
health="$(rpc '{"jsonrpc":"2.0","id":"health-1","params":{"name":"email.domain.health","arguments":{"domain":"example.com","observed_epoch":1788553800}}}' tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert len(r["domains"]) == 1 and r["domains"][0]["readiness"]["code"] == "DOCTOR_OPEN_RELAY_RISK"' <<<"${health}"
queue="$(rpc '{"jsonrpc":"2.0","id":"queue-1","params":{"name":"email.queue.status","arguments":{}}}' tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert r["total"] == 1 and not r["message_content_included"]' <<<"${queue}"
events="$(rpc "{\"jsonrpc\":\"2.0\",\"id\":\"events-1\",\"params\":{\"name\":\"email.events.query\",\"arguments\":{\"message_id\":\"${message_id}\",\"limit\":2}}}" tools/call)"
events_cursor="$(python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert len(r["events"]) == 2 and not r["message_content_included"]; print(r["next_cursor"])' <<<"${events}")"
events_page_2="$(rpc "{\"jsonrpc\":\"2.0\",\"id\":\"events-2\",\"params\":{\"name\":\"email.events.query\",\"arguments\":{\"message_id\":\"${message_id}\",\"after_cursor\":${events_cursor},\"limit\":2}}}" tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert len(r["events"]) >= 1' <<<"${events_page_2}"
reputation="$(rpc '{"jsonrpc":"2.0","id":"reputation-1","params":{"name":"email.reputation.get","arguments":{"domain":"example.com"}}}' tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert r["domains"][0]["domain"] == "example.com" and not r["raw_provider_evidence_included"]' <<<"${reputation}"
dns_plan="$(rpc '{"jsonrpc":"2.0","id":"dns-1","params":{"name":"email.dns.plan","arguments":{"domain":"example.com","ipv4":"192.0.2.10","current_records":[]}}}' tools/call)"
dns_hash="$(python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert r["code"] == "EMAIL_DNS_PLAN_READY" and r["current_source"] == "request"; print(r["plan_hash"])' <<<"${dns_plan}")"
dns_replay="$(rpc '{"jsonrpc":"2.0","id":"dns-2","params":{"name":"email.dns.plan","arguments":{"domain":"example.com","ipv4":"192.0.2.10","current_records":[]}}}' tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert r["plan_hash"] == sys.argv[1]' "${dns_hash}" <<<"${dns_replay}"
doctor="$(rpc '{"jsonrpc":"2.0","id":"doctor-1","params":{"name":"email.doctor","arguments":{"observed_epoch":1788553800}}}' tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert r["canonical_command"] == "kujo doctor email --json" and r["read_only"] and not r["production_send_enabled"]' <<<"${doctor}"

suppressed="$(rpc '{"jsonrpc":"2.0","id":"suppression-1","params":{"name":"email.suppression.check","arguments":{"recipient":"blocked@example.net"}}}' tools/call)"
rg -q 'EMAIL_SUPPRESSED_COMPLAINT' <<<"${suppressed}"

marketing="$(rpc '{"jsonrpc":"2.0","id":"marketing-1","params":{"name":"email.send","arguments":{"idempotency_key":"marketing-denied","kind":"marketing","from":"news@example.com","to":["reader@example.net"],"subject":"News","text":"Update","consent_ref":"list-1"}}}' tools/call)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["error"]["code"] == -32001 and d["error"]["data"]["code"] == "EMAIL_AUTH_SCOPE_DENIED"' <<<"${marketing}"

tenant_b_secret="$(<"${fixture_dir}/tenant-b.secret")"
tenant_b_send="$(curl --silent --fail -H "Authorization: Bearer ${tenant_b_secret}" -H 'Content-Type: application/json' -H 'Idempotency-Key: tenant-b-1' --data '{"kind":"transactional","from":"billing@tenant-b.example","to":["customer@example.net"],"subject":"Tenant B","text":"Private"}' "http://127.0.0.1:${api_port}/v1/messages")"
tenant_b_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["result"]["message_id"])' <<<"${tenant_b_send}")"
cross_tenant="$(rpc "{\"jsonrpc\":\"2.0\",\"id\":\"cross-tenant\",\"params\":{\"name\":\"email.message.trace\",\"arguments\":{\"message_id\":\"${tenant_b_id}\"}}}" tools/call)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["error"]["code"] == -32001 and d["error"]["data"]["code"] == "EMAIL_MESSAGE_UNKNOWN"' <<<"${cross_tenant}"
cross_domain="$(rpc '{"jsonrpc":"2.0","id":"cross-domain","params":{"name":"email.domain.health","arguments":{"domain":"tenant-b.example"}}}' tools/call)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["error"]["data"]["code"] == "EMAIL_DOMAIN_UNKNOWN"' <<<"${cross_domain}"
all_events="$(rpc '{"jsonrpc":"2.0","id":"events-all","params":{"name":"email.events.query","arguments":{"limit":200}}}' tools/call)"
python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]["response"]["data"]["result"]; assert all(e["message_id"] != sys.argv[1] for e in r["events"])' "${tenant_b_id}" <<<"${all_events}"
tenant_b_queue_status="$(curl --silent --output "${fixture_dir}/tenant-b-queue.json" --write-out '%{http_code}' -H "Authorization: Bearer ${tenant_b_secret}" "http://127.0.0.1:${api_port}/v1/queue/status")"
test "${tenant_b_queue_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${fixture_dir}/tenant-b-queue.json"

unknown="$(rpc '{"jsonrpc":"2.0","id":"unknown-1","params":{"name":"email.key.rotate","arguments":{}}}' tools/call)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["error"]["code"] == -32601 and d["error"]["data"]["code"] == "EMAIL_MCP_TOOL_UNKNOWN"' <<<"${unknown}"
invalid="$(rpc 'not-json' tools/call)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["error"]["code"] == -32700 and d["error"]["data"]["code"] == "EMAIL_MCP_JSON_INVALID"' <<<"${invalid}"

hostile_host_status="$(curl --silent --output "${fixture_dir}/hostile-host.json" --write-out '%{http_code}' -H 'Host: attacker.example' -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","id":"hostile","params":{}}' "http://127.0.0.1:${mcp_port}/mcp/v1/tools/list")"
test "${hostile_host_status}" = "403"
rg -q 'EMAIL_MCP_LOCAL_REQUEST_DENIED' "${fixture_dir}/hostile-host.json"
origin_status="$(curl --silent --output "${fixture_dir}/origin.json" --write-out '%{http_code}' -H 'Origin: https://attacker.example' -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","id":"origin","params":{}}' "http://127.0.0.1:${mcp_port}/mcp/v1/tools/list")"
test "${origin_status}" = "403"
plain_status="$(curl --silent --output "${fixture_dir}/plain.json" --write-out '%{http_code}' -H 'Content-Type: text/plain' --data '{"jsonrpc":"2.0","id":"plain","params":{}}' "http://127.0.0.1:${mcp_port}/mcp/v1/tools/list")"
test "${plain_status}" = "403"

python3 - <<'PY' >"${fixture_dir}/oversized.json"
import json
print(json.dumps({"jsonrpc":"2.0","id":"large","params":{"name":"email.suppression.check","arguments":{"recipient":"a" * 263000}}}))
PY
large_status="$(curl --silent --output "${fixture_dir}/large-response.json" --write-out '%{http_code}' -H 'Content-Type: application/json' --data-binary "@${fixture_dir}/oversized.json" "http://127.0.0.1:${mcp_port}/mcp/v1/tools/call")"
test "${large_status}" = "413"
rg -q 'EMAIL_MCP_REQUEST_TOO_LARGE' "${fixture_dir}/large-response.json"
curl --silent --fail "http://127.0.0.1:${mcp_port}/mcp/v1/health" >/dev/null

if rg -F "$(<"${fixture_dir}/mcp.secret")" "${fixture_dir}/mcp.log" "${fixture_dir}/health.json" >/dev/null; then exit 1; fi
python3 - "${repo_dir}/mcp/mcp.manifest.json" "${repo_dir}/schemas/mcp-tool-result.schema.json" <<'PY'
import json, pathlib, sys
manifest = json.loads(pathlib.Path(sys.argv[1]).read_text())
schema = json.loads(pathlib.Path(sys.argv[2]).read_text())
assert manifest["server"]["entrypoint"] == "server.kujo"
assert [t["name"] for t in manifest["tools"]] == schema["properties"]["tool"]["enum"]
assert all(t["implemented"] for t in manifest["tools"])
assert manifest["security"]["bind"] == "loopback-only"
PY

echo "mcp server integration tests: 49 passed"
