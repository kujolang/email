#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scenario="${1:---list}"
dry_run="false"
if [[ "${scenario}" == "--dry-run" ]]; then dry_run="true"; scenario="${2:-}"; fi

scenarios=(transactional-send smtp-submission inbound-parse marketing-unsubscribe hard-bounce complaint reputation-throttling relay-fallback dkim-rotation agent-workflow)
commands=(
  "bash tests/api_integration.sh"
  "bash tests/smtp_implicit_tls_submission.sh"
  "bash tests/inbound_mime_policy.sh"
  "bash tests/unsubscribe_key_rotation.sh"
  "bash tests/integration.sh"
  "bash tests/provider_reporter_integration.sh"
  "bash tests/scheduler_destination.sh"
  "bash tests/smtp_interop.sh"
  "bash tests/integration.sh"
  "bash tests/mcp_server_integration.sh"
)

if [[ "${scenario}" == "--list" || -z "${scenario}" ]]; then
  python3 - "${scenarios[@]}" <<'PY'
import json, sys
print(json.dumps({"schema":"dev.kujolang.email.examples.v1","scenarios":sys.argv[1:],"live_network":False}, sort_keys=True, separators=(",",":")))
PY
  exit 0
fi

selected=""
for index in "${!scenarios[@]}"; do
  if [[ "${scenarios[$index]}" == "${scenario}" ]]; then selected="${commands[$index]}"; break; fi
done
if [[ -z "${selected}" ]]; then
  printf '{"code":"EMAIL_EXAMPLE_UNKNOWN","ok":false,"scenario":"%s"}\n' "${scenario}" >&2
  exit 2
fi
if [[ "${dry_run}" == "true" ]]; then
  EXAMPLE_SCENARIO="${scenario}" EXAMPLE_COMMAND="${selected}" python3 - <<'PY'
import json, os
print(json.dumps({"command":os.environ["EXAMPLE_COMMAND"],"live_network":False,"ok":True,"scenario":os.environ["EXAMPLE_SCENARIO"],"schema":"dev.kujolang.email.example-plan.v1"}, sort_keys=True, separators=(",",":")))
PY
  exit 0
fi

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_ENABLE_LIVE_DELIVERY=0
export KUJO_EMAIL_ENABLE_HTTPS_SERVICE=0
cd "${repo_dir}"
exec bash -c "${selected}"
