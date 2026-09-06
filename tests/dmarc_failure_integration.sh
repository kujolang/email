#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-02T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/dmarc_failure.fixture" "${fixture_dir}/failure.arf" unused unused@example.invalid
ingested="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc-failure --file "${fixture_dir}/failure.arf")"
rg -q '"inserted": 1' <<<"${ingested}"
rg -q '"rfc": 9991' <<<"${ingested}"
rg -q '"suppression_action": "none"' <<<"${ingested}"
rg -q '"raw_included": false' <<<"${ingested}"

replay="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc-failure --file "${fixture_dir}/failure.arf")"
rg -q '"idempotent_replay": true' <<<"${replay}"
rg -q '"inserted": 0' <<<"${replay}"

listed="$("${repo_dir}/bin/kujo-email" feedback list)"
rg -q '"reported_domain": "example.com"' <<<"${listed}"
rg -q '"raw_included": false' <<<"${listed}"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM suppressions;")" = "0"
raw_file="$(find "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc-failure" -type f -name '*.arf' -print -quit)"
test -n "${raw_file}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${raw_file}")" = "600"

export KUJO_EMAIL_STATE_DIR="${fixture_dir}/other-state"
"${repo_dir}/bin/kujo-email" init other.example >/dev/null
denied="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc-failure --file "${fixture_dir}/failure.arf")"
rg -q 'EMAIL_DMARC_FAILURE_DOMAIN_BINDING_INVALID' <<<"${denied}"
test ! -d "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc-failure"

echo "RFC 9991 DMARC failure integration tests: 16 passed"
