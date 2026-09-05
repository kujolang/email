#!/usr/bin/env bash
set -euo pipefail

EMAIL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KUJO_ROOT="${KUJO_ROOT:-$(cd "${EMAIL_ROOT}/../kujo" && pwd)}"
FUZZ_SECONDS="${FUZZ_SECONDS:-15}"
RUN_ROOT="$(mktemp -d)"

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

echo "native binary fuzz evidence root: ${RUN_ROOT}"
echo "native binary coverage-guided fuzz targets: pass"
