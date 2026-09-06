#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-01T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
spool_dir="${fixture_dir}/state/smtp-spool"
mkdir -p "${spool_dir}"
chmod 700 "${spool_dir}"

old_temp="${spool_dir}/.kujo-private-spool-00000000-0000-4000-8000-000000000001.tmp"
old_final="${spool_dir}/em_smtp_spool_111111111111111111111111.eml"
referenced="${spool_dir}/em_smtp_spool_222222222222222222222222.eml"
active="${spool_dir}/.kujo-private-spool-00000000-0000-4000-8000-000000000002.tmp"
printf 'partial-data' >"${old_temp}"
printf 'orphan-final' >"${old_final}"
printf 'referenced-message' >"${referenced}"
printf 'active-data' >"${active}"
chmod 600 "${old_temp}" "${old_final}" "${referenced}" "${active}"
python3 - "${old_temp}" "${old_final}" "${referenced}" "${active}" <<'PY'
import os
import sys
for path in sys.argv[1:4]:
    os.utime(path, (1000, 1000))
os.utime(sys.argv[4], (9500, 9500))
PY

sqlite3 "${fixture_dir}/state/email.db" "INSERT INTO inbound_messages (id,tenant_id,mail_from,recipients_json,peer_address,message_sha256,message_size,raw_path,mime_json,state,received_at) VALUES ('em_inbound_ref','default','sender@remote.test','[\"user@example.com\"]','127.0.0.1:25','$(printf referenced-message | shasum -a 256 | awk '{print $1}')',18,'${referenced}','{}','RECEIVED','2026-09-01T00:00:00Z');"

plan="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600)"
plan_replay="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600)"
test "${plan}" = "${plan_replay}"
python3 - "${fixture_dir}/plan.json" "${plan}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[2])
assert payload["ok"] is True
data = payload["data"]
assert data["code"] == "SMTP_SPOOL_RECOVERY_PLANNED"
assert data["applied"] is False
assert len(data["actions"]) == 4
counts = {}
for action in data["actions"]:
    counts[action["action"]] = counts.get(action["action"], 0) + 1
assert counts == {"QUARANTINE": 2, "RETAIN": 1, "IGNORE_ACTIVE": 1}
assert len(data["plan_hash"]) > 20
open(sys.argv[1], "w", encoding="utf-8").write(json.dumps(payload, sort_keys=True))
PY
test -f "${old_temp}"
test -f "${old_final}"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM smtp_spool_recoveries;')" = "0"

applied="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600 --apply)"
python3 - "${applied}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[1])
assert payload["ok"] is True
data = payload["data"]
assert data["code"] == "SMTP_SPOOL_RECOVERY_APPLIED"
assert data["applied"] is True
assert len(data["receipts"]) == 2
assert all(item["state"] == "QUARANTINED" for item in data["receipts"])
assert all(len(item["sha256"]) == 64 for item in data["receipts"])
assert all(item["evidence_ref"].startswith("evidence:smtp-spool-recovery:") for item in data["receipts"])
PY
test ! -e "${old_temp}"
test ! -e "${old_final}"
test -f "${referenced}"
test -f "${active}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${spool_dir}/quarantine")" = "700"
test "$(find "${spool_dir}/quarantine" -type f -name '*.eml' | wc -l | tr -d ' ')" = "2"
test "$(find "${spool_dir}/quarantine" -type f -name '*.eml' -exec python3 "${repo_dir}/tests/file_stat.py" mode {} \; | sort -u)" = "600"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM smtp_spool_recoveries WHERE state='QUARANTINED' AND length(sha256)=64;")" = "2"

replay="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600 --apply)"
python3 - "${replay}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[1])
assert payload["ok"] is True
assert not any(item["action"] == "QUARANTINE" for item in payload["data"]["actions"])
assert payload["data"]["receipts"] == []
PY
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM smtp_spool_recoveries;')" = "2"

crash_source="${spool_dir}/em_smtp_spool_333333333333333333333333.eml"
printf 'crash-boundary' >"${crash_source}"
chmod 600 "${crash_source}"
python3 - "${crash_source}" <<'PY'
import os
import sys
os.utime(sys.argv[1], (1000, 1000))
PY
crash_plan="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600)"
recovery_id="$(python3 - "${crash_plan}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[1])
items = [item for item in payload["data"]["actions"] if item["action"] == "QUARANTINE"]
assert len(items) == 1
print(items[0]["id"])
PY
)"
crash_target="${spool_dir}/quarantine/${recovery_id}.eml"
sqlite3 "${fixture_dir}/state/email.db" "INSERT INTO smtp_spool_recoveries (id,original_path,quarantine_path,size,modified_epoch,state,reason_code,planned_at) VALUES ('${recovery_id}','${crash_source}','${crash_target}',14,1000,'PLANNED','SMTP_STALE_SPOOL_UNREFERENCED','2026-09-01T00:00:00Z');"
mv "${crash_source}" "${crash_target}"

readonly_reconcile="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600)"
python3 - "${readonly_reconcile}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[1])
assert payload["ok"] is True
assert payload["data"]["receipts"][0]["would_apply"] is True
PY
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT state FROM smtp_spool_recoveries WHERE id='${recovery_id}';")" = "PLANNED"

reconciled="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600 --apply)"
python3 - "${reconciled}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[1])
assert payload["ok"] is True
receipt = payload["data"]["receipts"][0]
assert receipt["state"] == "QUARANTINED"
assert receipt["code"] == "SMTP_STALE_SPOOL_QUARANTINED"
assert receipt["would_apply"] is False
PY
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT state FROM smtp_spool_recoveries WHERE id='${recovery_id}';")" = "QUARANTINED"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT length(sha256) FROM smtp_spool_recoveries WHERE id='${recovery_id}';")" = "64"

mv "${spool_dir}/quarantine" "${spool_dir}/quarantine-real"
ln -s "quarantine-real" "${spool_dir}/quarantine"
symlink_source="${spool_dir}/em_smtp_spool_444444444444444444444444.eml"
printf 'symlink-guard' >"${symlink_source}"
chmod 600 "${symlink_source}"
python3 - "${symlink_source}" <<'PY'
import os
import sys
os.utime(sys.argv[1], (1000, 1000))
PY
symlink_denied="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3600 --apply || true)"
python3 - "${symlink_denied}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[1])
assert payload["ok"] is False
assert payload["data"]["code"] == "SMTP_SPOOL_QUARANTINE_DIRECTORY_UNSAFE"
assert payload["data"]["applied"] is False
PY
test -f "${symlink_source}"
rm "${spool_dir}/quarantine"
mv "${spool_dir}/quarantine-real" "${spool_dir}/quarantine"

invalid="$(${repo_dir}/bin/kujo-email server spool-recover --now-epoch 10000 --min-age-seconds 3599 || true)"
python3 - "${invalid}" <<'PY'
import json
import sys
payload = json.loads(sys.argv[1])
assert payload["ok"] is False
assert payload["data"]["code"] == "SMTP_SPOOL_RECOVERY_INPUT_INVALID"
PY

echo "SMTP spool recovery tests: 38 passed"
