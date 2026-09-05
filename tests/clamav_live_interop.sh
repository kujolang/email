#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-clamav-interop.XXXXXX")"
clamd_pid=""
cleanup() {
  if [[ -n "${clamd_pid}" ]] && kill -0 "${clamd_pid}" 2>/dev/null; then
    kill "${clamd_pid}" 2>/dev/null || true
    wait "${clamd_pid}" 2>/dev/null || true
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" == "1" ]]; then
    printf 'ClamAV interoperability fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

kujo_bin="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
clamd_bin="${KUJO_EMAIL_CLAMD_BIN:-}"
clamscan_bin="${KUJO_EMAIL_CLAMSCAN_BIN:-}"
sigtool_bin="${KUJO_EMAIL_SIGTOOL_BIN:-}"
database_dir="${KUJO_EMAIL_CLAMAV_DATABASE_DIR:-}"
evidence_output="${KUJO_EMAIL_CLAMAV_EVIDENCE_OUTPUT:-}"

kujo_bin="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${kujo_bin}")"
clamd_bin="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${clamd_bin}")"
clamscan_bin="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${clamscan_bin}")"
sigtool_bin="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${sigtool_bin}")"
database_dir="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${database_dir}")"

for executable_file in "${kujo_bin}" "${clamd_bin}" "${clamscan_bin}" "${sigtool_bin}"; do
  [[ "${executable_file}" = /* && -f "${executable_file}" && ! -L "${executable_file}" && -x "${executable_file}" ]] || {
    printf 'clamav live interoperability: unsafe or missing executable\n' >&2
    exit 1
  }
done
[[ "${database_dir}" = /* && -d "${database_dir}" && ! -L "${database_dir}" ]] || {
  printf 'clamav live interoperability: unsafe or missing database directory\n' >&2
  exit 1
}
python3 - "${database_dir}" <<'PY'
import os
import stat
import sys
mode = stat.S_IMODE(os.stat(sys.argv[1], follow_symlinks=False).st_mode)
if mode & 0o022:
    raise SystemExit("clamav database directory is writable by group or others")
PY

for database_name in main.cvd daily.cvd bytecode.cvd; do
  database_file="${database_dir}/${database_name}"
  [[ -f "${database_file}" && ! -L "${database_file}" ]] || {
    printf 'clamav live interoperability: missing %s\n' "${database_name}" >&2
    exit 1
  }
  "${sigtool_bin}" --info "${database_file}" >"${fixture_dir}/${database_name}.info"
  rg -q '^Verification OK\.$' "${fixture_dir}/${database_name}.info"
done

daily_build="$(${sigtool_bin} --info "${database_dir}/daily.cvd" | sed -n 's/^Build time: //p')"
daily_version="$(${sigtool_bin} --info "${database_dir}/daily.cvd" | sed -n 's/^Version: //p')"
daily_signatures="$(${sigtool_bin} --info "${database_dir}/daily.cvd" | sed -n 's/^Signatures: //p')"
[[ "${daily_version}" =~ ^[0-9]+$ && "${daily_signatures}" =~ ^[0-9]+$ ]]
database_age_seconds="$(python3 - "${daily_build}" <<'PY'
from datetime import datetime, timezone
import sys
stamp = datetime.strptime(sys.argv[1], "%d %b %Y %H:%M %z")
age = int((datetime.now(timezone.utc) - stamp).total_seconds())
print(age)
PY
)"
[[ "${database_age_seconds}" =~ ^[0-9]+$ && "${database_age_seconds}" -le 172800 ]]

port="$(python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
)"
escaped_database_dir="$(printf '%s' "${database_dir}" | sed 's/[&|]/\\&/g')"
escaped_log_file="$(printf '%s' "${fixture_dir}/clamd.log" | sed 's/[&|]/\\&/g')"
sed -e "s|__DATABASE_DIRECTORY__|${escaped_database_dir}|g" \
  -e "s|__LOG_FILE__|${escaped_log_file}|g" \
  -e "s|__TCP_PORT__|${port}|g" \
  "${repo_dir}/tests/fixtures/clamd-live.conf.template" >"${fixture_dir}/clamd.conf"
chmod 600 "${fixture_dir}/clamd.conf"

"${clamd_bin}" --foreground --config-file="${fixture_dir}/clamd.conf" \
  --fail-if-cvd-older-than=2 >"${fixture_dir}/clamd.stdout" 2>"${fixture_dir}/clamd.stderr" &
clamd_pid="$!"
python3 - "${port}" "${clamd_pid}" <<'PY'
import os
import socket
import sys
import time
port = int(sys.argv[1])
pid = int(sys.argv[2])
for _ in range(600):
    try:
        os.kill(pid, 0)
    except OSError as exc:
        raise SystemExit("clamd exited before readiness") from exc
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=0.25) as sock:
            sock.sendall(b"zPING\0")
            if sock.recv(16) == b"PONG\0":
                break
    except OSError:
        time.sleep(0.05)
else:
    raise SystemExit("clamd readiness timeout")
PY

printf 'From: sender@example.net\r\nTo: user@example.com\r\nSubject: clean\r\n\r\nclean fixture\r\n' >"${fixture_dir}/clean.eml"
printf '%s%s%s\r\n' 'X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-' 'STANDARD-ANTIVIRUS-TEST-FILE!' '$H+H*' >"${fixture_dir}/eicar.eml"
chmod 600 "${fixture_dir}/clean.eml" "${fixture_dir}/eicar.eml"

"${kujo_bin}" run "${repo_dir}/tests/malware_probe.kujo" -- \
  "${fixture_dir}/clean.eml" 127.0.0.1 "${port}" 10000 >"${fixture_dir}/clean-vm.json"
"${kujo_bin}" run "${repo_dir}/tests/malware_probe.kujo" --interpreter -- \
  "${fixture_dir}/clean.eml" 127.0.0.1 "${port}" 10000 >"${fixture_dir}/clean-interpreter.json"
"${kujo_bin}" run "${repo_dir}/tests/malware_probe.kujo" -- \
  "${fixture_dir}/eicar.eml" 127.0.0.1 "${port}" 10000 >"${fixture_dir}/eicar-vm.json"
"${kujo_bin}" run "${repo_dir}/tests/malware_probe.kujo" --interpreter -- \
  "${fixture_dir}/eicar.eml" 127.0.0.1 "${port}" 10000 >"${fixture_dir}/eicar-interpreter.json"

jq -e '.ok == true and .code == "MALWARE_SCAN_CLEAN" and .outcome == "clean" and .body_included == false and .path_included == false' "${fixture_dir}/clean-vm.json" >/dev/null
jq -e '.ok == true and .code == "MALWARE_DETECTED" and .outcome == "detected" and (.signature | test("^[A-Za-z0-9._:+@-]{1,200}$")) and .body_included == false and .path_included == false' "${fixture_dir}/eicar-vm.json" >/dev/null
cmp "${fixture_dir}/clean-vm.json" "${fixture_dir}/clean-interpreter.json"
cmp "${fixture_dir}/eicar-vm.json" "${fixture_dir}/eicar-interpreter.json"

engine_version="$(${clamscan_bin} --database="${database_dir}" --version)"
[[ "${engine_version}" == */"${daily_version}"/* ]]
detected_signature="$(jq -r '.signature' "${fixture_dir}/eicar-vm.json")"
main_sha256="$(shasum -a 256 "${database_dir}/main.cvd" | awk '{print $1}')"
daily_sha256="$(shasum -a 256 "${database_dir}/daily.cvd" | awk '{print $1}')"
bytecode_sha256="$(shasum -a 256 "${database_dir}/bytecode.cvd" | awk '{print $1}')"
result="$(jq -cn \
  --arg observed_at "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
  --arg engine_version "${engine_version}" \
  --argjson daily_version "${daily_version}" \
  --argjson daily_signatures "${daily_signatures}" \
  --argjson database_age_seconds "${database_age_seconds}" \
  --arg main_sha256 "${main_sha256}" \
  --arg daily_sha256 "${daily_sha256}" \
  --arg bytecode_sha256 "${bytecode_sha256}" \
  --arg detected_signature "${detected_signature}" \
  '{schema:"dev.kujolang.email.clamav-certification.v1",status:"pass",observed_at:$observed_at,engine_version:$engine_version,database:{daily_version:$daily_version,daily_signatures:$daily_signatures,age_seconds:$database_age_seconds,max_age_seconds:172800,official_signatures_verified:true,sha256:{main:$main_sha256,daily:$daily_sha256,bytecode:$bytecode_sha256}},daemon:{bind:"loopback",stream_max_bytes:31457280,max_scan_bytes:31457280,max_file_bytes:31457280,max_scan_time_ms:10000,max_recursion:8,max_files:128,max_threads:4},adapter:{vm_clean_code:"MALWARE_SCAN_CLEAN",vm_detected_code:"MALWARE_DETECTED",detected_signature:$detected_signature,interpreter_parity:true,body_included:false,path_included:false}}')"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.loads(sys.argv[1]),json.load(open(sys.argv[2])))' \
  "${result}" "${repo_dir}/schemas/clamav-certification.schema.json"
if [[ -n "${evidence_output}" ]]; then
  mkdir -p "$(dirname "${evidence_output}")"
  printf '%s\n' "${result}" >"${evidence_output}"
fi
printf '%s\n' "${result}"
