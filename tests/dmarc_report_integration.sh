#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool create --name dmarc-source --ip 192.0.2.1 --domain example.com --apply >/dev/null
ingested="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${repo_dir}/tests/dmarc_aggregate.fixture.xml")"
rg -q '"inserted": 1' <<<"${ingested}"
rg -q '"records_inserted": 2' <<<"${ingested}"
rg -q '"messages": 5' <<<"${ingested}"
rg -q '"raw_content_included": false' <<<"${ingested}"
rg -q 'evidence:dmarc:' <<<"${ingested}"
if rg -q '<feedback>|<record>' <<<"${ingested}"; then exit 1; fi

replay="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${repo_dir}/tests/dmarc_aggregate.fixture.xml")"
rg -q '"idempotent_replay": true' <<<"${replay}"
rg -q '"inserted": 0' <<<"${replay}"

listed="$("${repo_dir}/bin/kujo-email" feedback list)"
rg -q '"external_report_id": "report-fixture-9990"' <<<"${listed}"
rg -q '"domain": "example.com"' <<<"${listed}"
rg -q '"raw_included": false' <<<"${listed}"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT signal_count FROM reputation_signals WHERE source_type='dmarc_record' AND signal_type='auth_failures';")" = "3"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT COUNT(*) FROM reputation_signals WHERE source_type='dmarc_record';")" = "1"

raw_file="$(find "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc" -type f -name '*.xml' -print -quit)"
test -n "${raw_file}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${raw_file}")" = "600"

export KUJO_EMAIL_STATE_DIR="${fixture_dir}/other-state"
"${repo_dir}/bin/kujo-email" init other.example >/dev/null
denied="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${repo_dir}/tests/dmarc_aggregate.fixture.xml")"
rg -q 'EMAIL_DMARC_REPORT_DOMAIN_BINDING_INVALID' <<<"${denied}"
test ! -d "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc"

echo "DMARC aggregate integration tests: 17 passed"
