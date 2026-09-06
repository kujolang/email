#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
ingested="$("${repo_dir}/bin/kujo-email" feedback ingest-tls-rpt --file "${repo_dir}/tests/fixtures/tls-rpt.json")"
rg -q '"inserted": 1' <<<"${ingested}"
rg -q '"failure_details_inserted": 1' <<<"${ingested}"
report_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["report"]["report_id"])' <<<"${ingested}")"
evidence_ref="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["evidence_ref"])' <<<"${ingested}")"

replay="$("${repo_dir}/bin/kujo-email" feedback ingest-tls-rpt --file "${repo_dir}/tests/fixtures/tls-rpt.json")"
rg -q '"idempotent_replay": true' <<<"${replay}"
rg -q '"inserted": 0' <<<"${replay}"

sed 's/Example Receiver/Conflicting Receiver/' "${repo_dir}/tests/fixtures/tls-rpt.json" >"${fixture_dir}/conflict.json"
set +e
conflict="$("${repo_dir}/bin/kujo-email" feedback ingest-tls-rpt --file "${fixture_dir}/conflict.json")"
set -e
rg -q 'EMAIL_TLS_REPORT_IDENTITY_CONFLICT' <<<"${conflict}"

listed="$("${repo_dir}/bin/kujo-email" feedback list)"
rg -q "${report_id}" <<<"${listed}"
rg -q 'certificate-host-mismatch' <<<"${listed}"
rg -q '"raw_included": false' <<<"${listed}"
if rg -q 'sending-mta-ip' <<<"${listed}"; then exit 1; fi

test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM tls_reports;')" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM tls_report_failures;')" = "1"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT reason_code FROM events WHERE message_id='${report_id}';")" = "EMAIL_TLS_REPORT_NORMALIZED"
test "$(sqlite3 "${fixture_dir}/state/email.db" "SELECT raw_evidence_ref FROM tls_reports WHERE id='${report_id}';")" = "${evidence_ref}"
raw_hash="${evidence_ref##*:}"
raw_path="${fixture_dir}/state/evidence/tls-rpt/${raw_hash}.json"
test -f "${raw_path}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${raw_path}")" = "600"

set +e
wrong_tenant="$("${repo_dir}/bin/kujo-email" feedback ingest-tls-rpt --tenant tenant-b --file "${repo_dir}/tests/fixtures/tls-rpt.json")"
set -e
rg -q 'EMAIL_TLS_REPORT_DOMAIN_BINDING_INVALID' <<<"${wrong_tenant}"
test "$(sqlite3 "${fixture_dir}/state/email.db" 'SELECT COUNT(*) FROM tls_reports;')" = "1"

echo "TLS report integration tests: 19 passed"
