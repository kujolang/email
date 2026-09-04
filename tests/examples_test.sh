#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
expected=(transactional-send smtp-submission inbound-parse marketing-unsubscribe hard-bounce complaint reputation-throttling relay-fallback dkim-rotation agent-workflow)
listed="$("${repo_dir}/examples/run-example.sh" --list)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["schema"] == "dev.kujolang.email.examples.v1" and d["scenarios"] == sys.argv[1:] and not d["live_network"]' "${expected[@]}" <<<"${listed}"

for scenario in "${expected[@]}"; do
  plan="$("${repo_dir}/examples/run-example.sh" --dry-run "${scenario}")"
  python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["ok"] and d["scenario"] == sys.argv[1] and d["command"].startswith("bash tests/") and not d["live_network"]' "${scenario}" <<<"${plan}"
done

set +e
"${repo_dir}/examples/run-example.sh" unknown >"${TMPDIR:-/tmp}/kujo-email-example-unknown.json" 2>&1
status=$?
set -e
test "${status}" = "2"
rg -q 'EMAIL_EXAMPLE_UNKNOWN' "${TMPDIR:-/tmp}/kujo-email-example-unknown.json"
rg -q 'KUJO_EMAIL_ENABLE_LIVE_DELIVERY=0' "${repo_dir}/examples/run-example.sh"
rg -q 'KUJO_EMAIL_ENABLE_HTTPS_SERVICE=0' "${repo_dir}/examples/run-example.sh"
echo "runnable example contract tests: 25 passed"
