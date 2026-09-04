#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
cleanup() {
  status=$?
  trap - EXIT
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" = "1" ]]; then
    printf 'MTA-STS fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
  exit "${status}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
"${repo_dir}/bin/kujo-email" init example.com >/dev/null
dns_plan="$("${repo_dir}/bin/kujo-email" dns plan --domain example.com)"
policy_id="$(python3 -c 'import json,sys; p=json.load(sys.stdin); print(next(r["content"].split("id=",1)[1] for r in p["data"]["changes"] if r["name"]=="_mta-sts.example.com"))' <<<"${dns_plan}")"

port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"
"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port}" --mta-sts-domain example.com \
  >"${fixture_dir}/server.log" 2>&1 &
server_pid="$!"
for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${port}/health" >/dev/null 2>&1; then break; fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then sed -n '1,120p' "${fixture_dir}/server.log"; exit 1; fi
  sleep 0.05
done

status="$(curl --silent --output "${fixture_dir}/policy.txt" --dump-header "${fixture_dir}/headers.txt" --write-out '%{http_code}' \
  -H 'Host: mta-sts.example.com' "http://127.0.0.1:${port}/.well-known/mta-sts.txt")"
test "${status}" = "200"
grep -q $'^version: STSv1\r$' "${fixture_dir}/policy.txt"
grep -q $'^mode: enforce\r$' "${fixture_dir}/policy.txt"
grep -q $'^mx: mail.example.com\r$' "${fixture_dir}/policy.txt"
grep -q $'^max_age: 604800\r$' "${fixture_dir}/policy.txt"
rg -qi '^content-type: text/plain; charset=utf-8' "${fixture_dir}/headers.txt"
rg -qi '^cache-control: public, max-age=604800' "${fixture_dir}/headers.txt"
wrong_host_status="$(curl --silent --output /dev/null --write-out '%{http_code}' -H 'Host: attacker.test' "http://127.0.0.1:${port}/.well-known/mta-sts.txt")"
test "${wrong_host_status}" = "404"
rg -q "${policy_id}" "${fixture_dir}/server.log"

echo "MTA-STS integration tests: 12 passed"
