#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"

python3 - "${repo_dir}/tests/dmarc_aggregate.fixture.xml" "${fixture_dir}" <<'PY'
import gzip
import pathlib
import sys
import zipfile

source = pathlib.Path(sys.argv[1]).read_bytes()
target = pathlib.Path(sys.argv[2])
(target / "report.xml.gz").write_bytes(gzip.compress(source, mtime=0))
with zipfile.ZipFile(target / "report.zip", "w", compression=zipfile.ZIP_DEFLATED) as archive:
    archive.writestr("report.xml", source.replace(b"report-fixture-9990", b"report-fixture-zip"))
with zipfile.ZipFile(target / "multiple.zip", "w", compression=zipfile.ZIP_DEFLATED) as archive:
    archive.writestr("one.xml", source)
    archive.writestr("two.xml", source)
with zipfile.ZipFile(target / "traversal.zip", "w", compression=zipfile.ZIP_DEFLATED) as archive:
    archive.writestr("../report.xml", source)
with zipfile.ZipFile(target / "non-xml.zip", "w", compression=zipfile.ZIP_DEFLATED) as archive:
    archive.writestr("report.txt", source)
(target / "oversized.xml.gz").write_bytes(gzip.compress(b"x" * (4 * 1024 * 1024 + 1), mtime=0))
(target / "invalid-utf8.xml.gz").write_bytes(gzip.compress(b"\xff\xfe", mtime=0))
(target / "invalid.xml.gz").write_bytes(b"not-gzip")
(target / "invalid.xml").write_bytes(b"\xff\xfe")
(target / "oversized-input.xml.gz").write_bytes(b"x" * (4 * 1024 * 1024 + 1))
PY
ln -s "${fixture_dir}/report.xml.gz" "${fixture_dir}/symlink.xml.gz"

KUJO_EMAIL_GZIP_FIXTURE="${fixture_dir}/report.xml.gz" \
KUJO_EMAIL_ZIP_FIXTURE="${fixture_dir}/report.zip" \
    "${KUJO_BIN}" run "${repo_dir}/tests/compressed_report_test.kujo"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool create --name dmarc-source --ip 192.0.2.1 --domain example.com --apply >/dev/null

gzip_result="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${fixture_dir}/report.xml.gz")"
rg -q '"inserted": 1' <<<"${gzip_result}"
rg -q '"input_format": "gzip"' <<<"${gzip_result}"
rg -q '"archive_entry": ""' <<<"${gzip_result}"
rg -q '"raw_content_included": false' <<<"${gzip_result}"
if rg -q '<feedback>|<record>' <<<"${gzip_result}"; then exit 1; fi

gzip_replay="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${fixture_dir}/report.xml.gz")"
rg -q '"idempotent_replay": true' <<<"${gzip_replay}"
test "$(find "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc" -type f -name '*.xml.gz' | wc -l | tr -d ' ')" = "1"
gzip_artifact="$(find "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc" -type f -name '*.xml.gz' -print -quit)"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${gzip_artifact}")" = "600"
cmp -s "${fixture_dir}/report.xml.gz" "${gzip_artifact}"

zip_result="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${fixture_dir}/report.zip")"
rg -q '"inserted": 1' <<<"${zip_result}"
rg -q '"input_format": "zip"' <<<"${zip_result}"
rg -q '"archive_entry": "report.xml"' <<<"${zip_result}"
zip_artifact="$(find "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc" -type f -name '*.zip' -print -quit)"
test -n "${zip_artifact}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${zip_artifact}")" = "600"
cmp -s "${fixture_dir}/report.zip" "${zip_artifact}"

listed="$("${repo_dir}/bin/kujo-email" feedback list)"
rg -q '"input_format": "gzip"' <<<"${listed}"
rg -q '"input_format": "zip"' <<<"${listed}"
rg -q '"archive_entry": "report.xml"' <<<"${listed}"
rg -q '"raw_included": false' <<<"${listed}"

for case in \
    "multiple.zip:EMAIL_COMPRESSED_REPORT_ZIP_INVALID" \
    "traversal.zip:EMAIL_COMPRESSED_REPORT_ZIP_INVALID" \
    "non-xml.zip:EMAIL_COMPRESSED_REPORT_ZIP_ENTRY_INVALID" \
    "oversized.xml.gz:EMAIL_COMPRESSED_REPORT_OUTPUT_LIMIT" \
    "invalid-utf8.xml.gz:EMAIL_COMPRESSED_REPORT_UTF8_INVALID" \
    "invalid.xml.gz:EMAIL_COMPRESSED_REPORT_GZIP_INVALID" \
    "invalid.xml:EMAIL_COMPRESSED_REPORT_UTF8_INVALID" \
    "oversized-input.xml.gz:EMAIL_COMPRESSED_REPORT_INPUT_LIMIT" \
    "symlink.xml.gz:EMAIL_COMPRESSED_REPORT_FILE_UNSAFE"
do
    file="${case%%:*}"
    expected="${case#*:}"
    denied="$("${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${fixture_dir}/${file}")"
    rg -q "${expected}" <<<"${denied}"
done

test "$(find "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc" -type f | wc -l | tr -d ' ')" = "2"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM dmarc_reports;')" = "2"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM schema_migrations WHERE version=20 AND name='bounded-compressed-dmarc-reports';")" = "1"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM dmarc_reports WHERE length(raw_sha256)=64 AND length(artifact_sha256)=64;")" = "2"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM dmarc_reports WHERE raw_evidence_ref='evidence:dmarc:' || artifact_sha256;")" = "2"

echo "compressed DMARC integration tests: 33 passed"
