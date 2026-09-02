#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
client_pid=""
cleanup() {
  if [[ -n "${client_pid}" ]] && kill -0 "${client_pid}" 2>/dev/null; then
    kill "${client_pid}" 2>/dev/null || true
    wait "${client_pid}" 2>/dev/null || true
  fi
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
credential_out="$("${repo_dir}/bin/kujo-email" credential create --name upload-recovery \
  --scopes email:blob:write --secret-output-file "${fixture_dir}/credential.secret" --apply)"
rg -q '"secret_material_included": false' <<<"${credential_out}"
port="$(python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
)"
"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port}" >"${fixture_dir}/server.log" 2>&1 &
server_pid="$!"
for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${port}/health" >/dev/null 2>&1; then break; fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then sed -n '1,120p' "${fixture_dir}/server.log"; exit 1; fi
  sleep 0.05
done

python3 "${repo_dir}/tests/slow_http_upload.py" --port "${port}" --credential-file "${fixture_dir}/credential.secret" &
client_pid="$!"
spool_dir="${KUJO_EMAIL_STATE_DIR}/http-upload-spool"
partial=""
for _ in $(seq 1 200); do
  partial="$(find "${spool_dir}" -maxdepth 1 -type f -name '.kujo-http-upload-*.body' -size +0c -print -quit 2>/dev/null || true)"
  [[ -n "${partial}" ]] && break
  sleep 0.05
done
test -n "${partial}"
test "$(python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode))[2:])' "${partial}")" = "600"
test "$(python3 -c 'import os,sys; print(os.stat(sys.argv[1]).st_size)' "${partial}")" -le 1048576

kill -KILL "${server_pid}"
wait "${server_pid}" 2>/dev/null || true
server_pid=""
kill "${client_pid}" 2>/dev/null || true
wait "${client_pid}" 2>/dev/null || true
client_pid=""
test -f "${partial}"
touch -t 202001010000 "${partial}"

plan="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_PLANNED' <<<"${plan}"
rg -q 'HTTP_UPLOAD_SPOOL' <<<"${plan}"
rg -q 'EMAIL_ARTIFACT_ORPHAN_GRACE_EXPIRED' <<<"${plan}"
rg -q '"path_material_included": false' <<<"${plan}"
if rg -q "${fixture_dir}|interrupted.bin" <<<"${plan}"; then exit 1; fi
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin); schema=json.load(open(sys.argv[1])); jsonschema.validate(payload["data"],schema)' "${repo_dir}/schemas/artifact-collection.schema.json" <<<"${plan}"
plan_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${plan}")"
applied="$("${repo_dir}/bin/kujo-email" artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20 --plan-hash "${plan_hash}" --apply)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_APPLIED' <<<"${applied}"
rg -q 'EMAIL_ARTIFACT_COLLECTED' <<<"${applied}"
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin); schema=json.load(open(sys.argv[1])); jsonschema.validate(payload["data"],schema)' "${repo_dir}/schemas/artifact-collection.schema.json" <<<"${applied}"
test ! -e "${partial}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM artifact_collection_receipts WHERE artifact_type='HTTP_UPLOAD_SPOOL' AND state='DELETED';")" = "1"

echo "HTTP blob interrupted-upload recovery checks: 18"
