#!/usr/bin/env bash
set -euo pipefail

EMAIL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KUJO_ROOT="${KUJO_ROOT:-$(cd "${EMAIL_ROOT}/../kujo" && pwd)}"
FUZZ_SECONDS="${FUZZ_SECONDS:-15}"
RUN_ROOT="$(mktemp -d)"
campaign_started_epoch="$(date +%s)"
cleanup() {
  status=$?
  trap - EXIT
  if [[ "${status}" -ne 0 || "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" = "1" ]]; then
    printf 'native binary fuzz fixture retained at %s\n' "${RUN_ROOT}" >&2
  else
    rm -rf "${RUN_ROOT}"
  fi
  exit "${status}"
}
trap cleanup EXIT

if ! [[ "${FUZZ_SECONDS}" =~ ^[1-9][0-9]*$ ]]; then
  echo "FUZZ_SECONDS must be a positive integer" >&2
  exit 2
fi

if [[ ! -x "${KUJO_ROOT}/scripts/fuzz_smoke.sh" ]]; then
  echo "Kujo fuzz workflow not found at ${KUJO_ROOT}" >&2
  exit 2
fi

"${KUJO_ROOT}/scripts/fuzz_smoke.sh" --check-prereqs
"${KUJO_ROOT}/scripts/fuzz_smoke.sh" \
  --max-total-time "${FUZZ_SECONDS}" \
  --run-root "${RUN_ROOT}" \
  gzip_bounded zip_single_bounded

if find "${RUN_ROOT}/artifacts" -type f -print -quit 2>/dev/null | grep -q .; then
  echo "native binary fuzzing produced a crash artifact" >&2
  exit 1
fi

if [[ -n "${KUJO_EMAIL_NATIVE_FUZZ_OUTPUT:-}" ]]; then
  campaign_finished_epoch="$(date +%s)"
  mkdir -p "$(dirname "${KUJO_EMAIL_NATIVE_FUZZ_OUTPUT}")"
  python3 - "${KUJO_EMAIL_NATIVE_FUZZ_OUTPUT}" "${FUZZ_SECONDS}" "$((campaign_finished_epoch - campaign_started_epoch))" <<'PY'
import json, sys
path, seconds, duration = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
receipt = {
    "schema": "dev.kujolang.email.native-fuzz-soak.v1",
    "status": "pass",
    "targets": ["gzip_bounded", "zip_single_bounded"],
    "max_total_time_seconds_per_target": seconds,
    "duration_seconds": duration,
    "crash_artifact_count": 0,
    "timeout_or_oom": False,
    "content_included": False,
}
with open(path, "w", encoding="utf-8") as handle:
    json.dump(receipt, handle, sort_keys=True, separators=(",", ":"))
    handle.write("\n")
PY
fi

echo "native binary coverage-guided fuzz targets: pass"
