#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
guest_script="${repo_dir}/tests/systemd_live_guest.sh"
output="${KUJO_EMAIL_SYSTEMD_LIVE_OUTPUT:-${repo_dir}/evidence/systemd-live/receipt.json}"
soak_seconds="${KUJO_EMAIL_SYSTEMD_SOAK_SECONDS:-130}"
started_epoch="$(date +%s)"
setup_pass=false
soak_pass=false
restart_pass=false
reboot_pass=false
cleanup_required=false

if [[ ! "${soak_seconds}" =~ ^[0-9]+$ ]] || (( soak_seconds < 130 || soak_seconds > 1800 )); then
  printf 'KUJO_EMAIL_SYSTEMD_SOAK_SECONDS must be an integer from 130 through 1800\n' >&2
  exit 2
fi
command -v colima >/dev/null
colima status >/dev/null

cleanup() {
  if [[ "${cleanup_required}" = true ]]; then
    colima start --cpu 6 --memory 8 --disk 60 >/dev/null 2>&1 || true
    colima ssh -- bash "${guest_script}" cleanup "${repo_dir}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

colima ssh -- bash "${guest_script}" setup "${repo_dir}" >/dev/null
setup_pass=true
cleanup_required=true

sleep "${soak_seconds}"
colima ssh -- bash "${guest_script}" verify "${repo_dir}" >/dev/null
soak_pass=true

colima ssh -- bash "${guest_script}" restart "${repo_dir}" >/dev/null
restart_pass=true

colima stop >/dev/null
colima start --cpu 6 --memory 8 --disk 60 >/dev/null
for _ in $(seq 1 60); do
  if colima ssh -- bash "${guest_script}" verify "${repo_dir}" >/dev/null 2>&1; then
    reboot_pass=true
    break
  fi
  sleep 1
done
test "${reboot_pass}" = true

colima ssh -- bash "${guest_script}" cleanup "${repo_dir}" >/dev/null
cleanup_required=false
finished_epoch="$(date +%s)"

mkdir -p "$(dirname "${output}")"
python3 - "${output}" "${repo_dir}/schemas/systemd-live-certification.schema.json" \
  "$((finished_epoch - started_epoch))" "${soak_seconds}" \
  "${setup_pass}" "${soak_pass}" "${restart_pass}" "${reboot_pass}" <<'PY'
import json
import sys
from pathlib import Path

import jsonschema

output = Path(sys.argv[1])
schema_path = Path(sys.argv[2])
receipt = {
    "schema": "dev.kujolang.email.systemd-live-certification.v1",
    "status": "pass",
    "platform": {
        "distribution": "Ubuntu 24.04 LTS",
        "architecture": "x86_64",
        "init": "systemd",
        "environment": "local-colima-vm",
    },
    "services": 5,
    "working_directory_verified": True,
    "unprivileged_user_verified": True,
    "loopback_listeners_verified": True,
    "soak_seconds": int(sys.argv[4]),
    "setup_passed": sys.argv[5] == "true",
    "soak_passed": sys.argv[6] == "true",
    "forced_restart_passed": sys.argv[7] == "true",
    "vm_reboot_recovery_passed": sys.argv[8] == "true",
    "duration_seconds": int(sys.argv[3]),
    "public_network_claim": False,
    "secrets_included": False,
    "message_content_included": False,
}
schema = json.loads(schema_path.read_text())
jsonschema.validate(receipt, schema)
output.write_text(json.dumps(receipt, sort_keys=True, separators=(",", ":")) + "\n")
PY

printf 'live systemd certification passed\n'
