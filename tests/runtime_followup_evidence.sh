#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 - "${repo_dir}/evidence/runtime-followup/workcell.json" <<'PY'
import json, re, sys
r = json.load(open(sys.argv[1]))
assert r["schema"] == "email.runtime-followup.workcell.v1"
for field in ("workload_passed", "verification", "receipt_integrity_passed", "read_only_root", "no_new_privileges"):
    assert r[field] is True, field
assert r["exit_code"] == 0 and r["cleanup_status"] == "complete"
assert r["network_mode"] == "none" and r["workspace_strategy"] == "isolated-clone"
assert r["host_socket_mounted"] is False and r["external_certification"] is False
assert r["capabilities_dropped"] == "ALL"
assert r["kujo_invocations"] == 11 and r["configuration_checks"] == 4
assert re.fullmatch(r"[0-9a-f]{40}", r["source_commit"])
assert re.fullmatch(r"[0-9a-f]{64}", r["runtime_binary_sha256"])
assert re.fullmatch(r"sha256:[0-9a-f]{64}", r["image_digest"])
assert r["run_id"] in r["raw_receipt"]
print("Isolated Workcell retained receipt contract: passed")
PY
