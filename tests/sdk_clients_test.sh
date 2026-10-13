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
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

python3 "${repo_dir}/tests/sdk_python_test.py"
python3 "${repo_dir}/tests/sdk_transport_security.py"
python3 "${repo_dir}/tests/sdk_failure_contract.py"
python3 "${repo_dir}/tests/sdk_upload_bound.py"
tsc --strict --target ES2020 --module commonjs --lib ES2020,DOM --rootDir "${repo_dir}" --outDir "${fixture_dir}/typescript" \
  "${repo_dir}/sdk/typescript/index.ts" "${repo_dir}/tests/sdk_typescript_test.ts"
node "${fixture_dir}/typescript/tests/sdk_typescript_test.js"
node "${repo_dir}/tests/sdk_transport_security.cjs" "${fixture_dir}/typescript/sdk/typescript/index.js"
node "${repo_dir}/tests/sdk_failure_contract.cjs" "${fixture_dir}/typescript/sdk/typescript/index.js"
node "${repo_dir}/tests/sdk_fragmented_response.cjs" "${fixture_dir}/typescript/sdk/typescript/index.js"
"${KUJO_BIN}" run --interpreter "${repo_dir}/tests/sdk_kujo_test.kujo"
"${KUJO_BIN}" run "${repo_dir}/tests/sdk_kujo_test.kujo"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
credential_out="$("${repo_dir}/bin/kujo-email" credential create --name sdk-live \
  --scopes email:send:transactional,email:message:read-own,email:blob:write \
  --secret-output-file "${fixture_dir}/sdk.secret" --apply)"
rg -q '"secret_material_included": false' <<<"${credential_out}"
credential="$(<"${fixture_dir}/sdk.secret")"
port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port}" >"${fixture_dir}/server.log" 2>&1 &
server_pid="$!"
for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${port}/health" >/dev/null 2>&1; then break; fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then sed -n '1,120p' "${fixture_dir}/server.log"; exit 1; fi
  sleep 0.05
done
printf 'sdk-streamed-upload' >"${fixture_dir}/sdk-upload.bin"
chmod 600 "${fixture_dir}/sdk-upload.bin"
KUJO_EMAIL_SDK_BASE_URL="http://127.0.0.1:${port}" KUJO_EMAIL_SDK_CREDENTIAL="${credential}" \
  KUJO_EMAIL_SDK_UPLOAD_PATH="${fixture_dir}/sdk-upload.bin" \
  "${KUJO_BIN}" run "${repo_dir}/tests/sdk_kujo_live.kujo"

kill "${server_pid}"
wait "${server_pid}" 2>/dev/null || true
server_pid=""
if rg -q "${credential}" "${fixture_dir}/server.log"; then exit 1; fi

echo "SDK client contract tests: passed"
