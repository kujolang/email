#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
if [[ "${kujo_bin}" == */* ]]; then
    kujo_bin="$(cd "$(dirname "${kujo_bin}")" && pwd)/$(basename "${kujo_bin}")"
fi
fixture_dir="$(mktemp -d /tmp/kujo-email-doctor-profile.XXXXXX)"
state_dir="${fixture_dir}/state"

not_configured_status=0
not_configured="$(cd "${repo_dir}" && KUJO_EMAIL_STATE_DIR="${state_dir}" KUJO_EMAIL_DOCTOR_NOW_EPOCH=100 "${kujo_bin}" doctor email --json 2>/dev/null)" || not_configured_status=$?
test "${not_configured_status}" -eq 1
python3 - "${not_configured}" <<'PY'
import json, sys
report = json.loads(sys.argv[1])
assert report["profile"] == "email"
assert report["readiness"] == "NOT_CONFIGURED"
assert report["production_send_enabled"] is False
assert report["profile_data"]["secret_material_included"] is False
PY

KUJO_BIN="${kujo_bin}" KUJO_EMAIL_STATE_DIR="${state_dir}" "${repo_dir}/bin/kujo-email" init example.com >/dev/null
before_manifest="${fixture_dir}/before-state.sha256"
after_manifest="${fixture_dir}/after-state.sha256"
find "${state_dir}" -type f -exec shasum -a 256 {} \; | sed "s#${state_dir}/##" | LC_ALL=C sort >"${before_manifest}"
configured_status=0
configured_path="${fixture_dir}/configured.json"
(cd "${repo_dir}" && KUJO_EMAIL_STATE_DIR="${state_dir}" KUJO_EMAIL_DOCTOR_NOW_EPOCH=100 "${kujo_bin}" doctor email --deep --json 2>/dev/null >"${configured_path}") || configured_status=$?
test "${configured_status}" -eq 1
find "${state_dir}" -type f -exec shasum -a 256 {} \; | sed "s#${state_dir}/##" | LC_ALL=C sort >"${after_manifest}"
cmp "${before_manifest}" "${after_manifest}"
"${kujo_bin}" run "${repo_dir}/tests/doctor_profile_schema_fixture.kujo" -- "${configured_path}" >/dev/null
python3 - "${configured_path}" <<'PY'
import json, pathlib, sys
report = json.loads(pathlib.Path(sys.argv[1]).read_text())
assert report["tool"] == "kujo-doctor"
assert report["profile"] == "email"
assert report["schema_version"] == "0.1.0"
assert report["readiness"] == "SECURITY_FAILED"
assert report["production_send_enabled"] is False
assert report["profile_data"]["deep"] is True
assert report["profile_data"]["observed_epoch"] == 100
assert report["profile_data"]["domains"][0]["domain"] == "example.com"
ids = {check["id"] for check in report["checks"]}
assert "email.example.com.security.open_relay" in ids
assert "email.example.com.tls.submission" in ids
assert "email.example.com.dns.authentication" in ids
assert "email.deep.active_checks" in ids
PY

outside_status=0
outside_path="${fixture_dir}/outside.json"
(cd "${fixture_dir}" && KUJO_PACK_PATH="${repo_dir}/.kujo/packs/email" KUJO_EMAIL_STATE_DIR="${state_dir}" KUJO_EMAIL_DOCTOR_NOW_EPOCH=100 "${kujo_bin}" doctor email --json 2>/dev/null >"${outside_path}") || outside_status=$?
test "${outside_status}" -eq 1
python3 - "${outside_path}" <<'PY'
import json, pathlib, sys
report = json.loads(pathlib.Path(sys.argv[1]).read_text())
assert report["profile"] == "email"
assert report["readiness"] == "SECURITY_FAILED"
assert report["profile_data"]["deep"] is False
PY

human_status=0
human="$(cd "${repo_dir}" && KUJO_EMAIL_STATE_DIR="${state_dir}" KUJO_EMAIL_DOCTOR_NOW_EPOCH=100 "${kujo_bin}" doctor email 2>/dev/null)" || human_status=$?
test "${human_status}" -eq 1
grep -F "readiness: SECURITY_FAILED" <<<"${human}" >/dev/null
grep -F "production send: false" <<<"${human}" >/dev/null

local_help="$(KUJO_EMAIL_STATE_DIR="${state_dir}" "${kujo_bin}" run "${repo_dir}/src/main.kujo")"
python3 - "${local_help}" <<'PY'
import json, sys
commands = json.loads(sys.argv[1])["data"]["commands"]
assert not any(command == "doctor" or command.startswith("doctor ") for command in commands)
PY
local_doctor="$(KUJO_BIN="${kujo_bin}" KUJO_EMAIL_STATE_DIR="${state_dir}" "${repo_dir}/bin/kujo-email" doctor)"
grep -F "EMAIL_COMMAND_UNKNOWN" <<<"${local_doctor}" >/dev/null

profiles="$(cd "${repo_dir}" && "${kujo_bin}" doctor --list-profiles --json)"
python3 - "${profiles}" <<'PY'
import json, sys
report = json.loads(sys.argv[1])
assert "email" in report["profiles"]
PY

printf 'canonical Kujo Doctor Email profile tests: 29 passed\n'
