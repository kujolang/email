#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
output="${KUJO_EMAIL_PROTOCOL_FUZZ_OUTPUT:-${repo_dir}/evidence/sustained-hardening/protocol-fuzz.json}"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT
expected='protocol fuzz tests: 2050 deterministic parser assertions passed; corpus=8733e1d78309f50c017a7a56b7534ca4634f1b7bf9bcba14fa355ecf91987e93'
campaign_started_epoch="$(date +%s)"

for runtime in vm interpreter; do
  : >"${fixture_dir}/${runtime}.txt"
  for _ in $(seq 1 5); do
    if [[ "${runtime}" == "interpreter" ]]; then
      "${kujo_bin}" run --interpreter "${repo_dir}/tests/protocol_fuzz_test.kujo" \
        2>/dev/null | tail -n 1 >>"${fixture_dir}/${runtime}.txt"
    else
      "${kujo_bin}" run "${repo_dir}/tests/protocol_fuzz_test.kujo" \
        2>/dev/null | tail -n 1 >>"${fixture_dir}/${runtime}.txt"
    fi
  done
  test "$(wc -l <"${fixture_dir}/${runtime}.txt" | tr -d ' ')" = "5"
  test "$(sort -u "${fixture_dir}/${runtime}.txt" | wc -l | tr -d ' ')" = "1"
  test "$(sed -n '1p' "${fixture_dir}/${runtime}.txt")" = "${expected}"
done
cmp "${fixture_dir}/vm.txt" "${fixture_dir}/interpreter.txt"

mkdir -p "$(dirname "${output}")"
campaign_finished_epoch="$(date +%s)"
python3 - "${output}" "${repo_dir}/schemas/protocol-fuzz-soak.schema.json" "$((campaign_finished_epoch - campaign_started_epoch))" <<'PY'
import json, sys
from pathlib import Path
import jsonschema
receipt = {
    "schema": "dev.kujolang.email.protocol-fuzz-soak.v1",
    "status": "pass",
    "runs_per_runtime": 5,
    "assertions": 20500,
    "corpus_sha256": "8733e1d78309f50c017a7a56b7534ca4634f1b7bf9bcba14fa355ecf91987e93",
    "runtime_parity": True,
    "duration_seconds": int(sys.argv[3]),
    "content_included": False,
}
jsonschema.validate(receipt, json.loads(Path(sys.argv[2]).read_text()))
Path(sys.argv[1]).write_text(json.dumps(receipt, sort_keys=True, separators=(",", ":")) + "\n")
PY

printf 'protocol fuzz soak passed\n'
