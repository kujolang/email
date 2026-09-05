#!/usr/bin/env bash
set -euo pipefail

: "${KUJO_EMAIL_CLAMD_BIN:?set KUJO_EMAIL_CLAMD_BIN}"
: "${KUJO_EMAIL_CLAMSCAN_BIN:?set KUJO_EMAIL_CLAMSCAN_BIN}"
: "${KUJO_EMAIL_SIGTOOL_BIN:?set KUJO_EMAIL_SIGTOOL_BIN}"
: "${KUJO_EMAIL_CLAMAV_DATABASE_DIR:?set KUJO_EMAIL_CLAMAV_DATABASE_DIR}"

KUJO_BIN="${KUJO_BIN:-../kujo/target/debug/kujo}" \
KUJO_EMAIL_CLAMAV_EVIDENCE_OUTPUT="evidence/clamav-live/certification.json" \
bash tests/clamav_live_interop.sh >/dev/null
python3 -m json.tool evidence/clamav-live/certification.json >/dev/null
python3 -m json.tool schemas/clamav-certification.schema.json >/dev/null
python3 -m json.tool eval.clamav-live.json >/dev/null
bash tests/clamav_live_evidence.sh
KUJO_BIN="${KUJO_BIN:-../kujo/target/debug/kujo}" ../spec/scripts/spec validate specs/clamav-live-certification.spec.json --strict --json >/dev/null
KUJO="${KUJO_BIN:-../kujo/target/debug/kujo}" /Users/robertdevore/.local/bin/packwrite validate >/dev/null
git diff --check
