#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kennel_dir="${KENNEL_ROOT:-${repo_dir}/../kennel}"
kujo_bin="$(command -v "${KUJO_BIN:-kujo}")"
commit="$(git -C "${repo_dir}" rev-parse HEAD)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

git clone --quiet --shared --no-checkout "${repo_dir}" "${fixture_dir}/source"
git -C "${fixture_dir}/source" checkout --quiet --detach "${commit}"
mkdir "${fixture_dir}/builder" "${fixture_dir}/home"
cp "${repo_dir}/tests/kennel_preview_artifact.kujo" "${fixture_dir}/builder/"
(
  cd "${fixture_dir}/builder"
  KUJO_MODULE_PATH="${kennel_dir}" "${kujo_bin}" run kennel_preview_artifact.kujo --interpreter -- \
    "${fixture_dir}/source" "${fixture_dir}/installed" "${commit}"
)

# Validate only the installed tree with fresh state and built-in pack discovery.
(
  cd "${fixture_dir}/installed"
  unset KUJO_PACK_PATH KUJO_MODULE_PATH KUJO_EMAIL_ENTRY_PATH
  export HOME="${fixture_dir}/home" KUJO_BIN="${kujo_bin}"
  export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
  export KUJO_EMAIL_NOW=2026-08-31T00:00:00Z
  ./bin/kujo-email init example.com >"${fixture_dir}/init.json"
  ./bin/kujo-email migration status >"${fixture_dir}/migration.json"
  ./bin/kujo-email-mcp --self-check >"${fixture_dir}/mcp.json"
  doctor_exit=0
  "${kujo_bin}" doctor email --json >"${fixture_dir}/doctor.json" || doctor_exit=$?
  test "${doctor_exit}" -eq 1
)
python3 - "${fixture_dir}" <<'PYTHON'
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])

def report(name):
    return json.loads((root / f"{name}.json").read_text())

assert report("init")["ok"] is True
assert report("migration")["ok"] is True
mcp = report("mcp")
assert mcp["ok"] is True and mcp["tool_count"] > 0 and mcp["network_started"] is False
doctor = report("doctor")
assert doctor["profile"] == "email" and doctor["readiness"] == "SECURITY_FAILED"
assert doctor["production_send_enabled"] is False
PYTHON
printf 'Clean Kennel preview install: CLI, migrations, MCP and Doctor passed.\n'
