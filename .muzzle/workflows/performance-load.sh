#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/release/kujo}"
KUJO_EMAIL_PERFORMANCE_COUNT="${KUJO_EMAIL_PERFORMANCE_COUNT:-64}" \
KUJO_EMAIL_PERFORMANCE_CONCURRENCY="${KUJO_EMAIL_PERFORMANCE_CONCURRENCY:-4}" \
KUJO_EMAIL_PERFORMANCE_OUTPUT="${KUJO_EMAIL_PERFORMANCE_OUTPUT:-evidence/sustained-hardening/single-node.json}" \
KUJO_BIN="${KUJO_BIN}" bash tests/performance_load.sh
"${KUJO_BIN}" check tests/performance_primitives.kujo
python3 -m py_compile tests/load_client.py
python3 -m json.tool schemas/performance-report.schema.json >/dev/null
python3 -c 'import json,jsonschema; jsonschema.validate(json.load(open("evidence/sustained-hardening/single-node.json")),json.load(open("schemas/performance-report.schema.json")))'
python3 -m json.tool eval.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
git diff --check
