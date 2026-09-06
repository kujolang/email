#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-08-31T00:00:00Z"
export KUJO_EMAIL_NOW_EPOCH="1788134400"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" init other.example --tenant tenant-b >/dev/null

dsn_message="$(${repo_dir}/bin/kujo-email send --from billing@example.com --to dsn-recipient@example.net --kind transactional --subject Receipt --text 'Receipt body' --idempotency-key feedback-api-dsn)"
dsn_message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${dsn_message}")"
arf_message="$(${repo_dir}/bin/kujo-email send --from billing@example.com --to arf-recipient@example.net --kind transactional --subject Alert --text 'Alert body' --idempotency-key feedback-api-arf)"
arf_message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${arf_message}")"

python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/dsn_hard.fixture" "${fixture_dir}/hard.dsn" "${dsn_message_id}" dsn-recipient@example.net
python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/arf_complaint.fixture" "${fixture_dir}/complaint.arf" "${arf_message_id}" arf-recipient@example.net
python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/dmarc_failure.fixture" "${fixture_dir}/dmarc-failure.arf" unused unused@example.invalid
python3 - "${fixture_dir}" "${repo_dir}" <<'PY'
import base64
import gzip
import json
import pathlib
import sys

target = pathlib.Path(sys.argv[1])
repo = pathlib.Path(sys.argv[2])
sources = {
    "dsn": (target / "hard.dsn", "text"),
    "arf": (target / "complaint.arf", "text"),
    "dmarc-failure": (target / "dmarc-failure.arf", "text"),
    "tls-rpt": (repo / "tests/fixtures/tls-rpt.json", "json"),
}
for name, (path, format_name) in sources.items():
    payload = {"artifact_base64": base64.b64encode(path.read_bytes()).decode(), "format": format_name, "observed_epoch": 1788134400}
    (target / f"{name}.json").write_text(json.dumps(payload, sort_keys=True, separators=(",", ":")))
xml = (repo / "tests/dmarc_aggregate.fixture.xml").read_bytes()
compressed = gzip.compress(xml, mtime=0)
(target / "dmarc.json").write_text(json.dumps({"artifact_base64": base64.b64encode(compressed).decode(), "format": "gzip"}, sort_keys=True, separators=(",", ":")))
PY

feedback_out="$(${repo_dir}/bin/kujo-email credential create --name feedback-api --scopes email:feedback:ingest --secret-output-file "${fixture_dir}/feedback.secret" --apply)"
feedback_secret="$(<"${fixture_dir}/feedback.secret")"
limited_out="$(${repo_dir}/bin/kujo-email credential create --name feedback-limited --scopes email:suppression:check --secret-output-file "${fixture_dir}/limited.secret" --apply)"
limited_secret="$(<"${fixture_dir}/limited.secret")"
tenant_b_out="$(${repo_dir}/bin/kujo-email credential create --tenant tenant-b --name feedback-tenant-b --scopes email:feedback:ingest --secret-output-file "${fixture_dir}/tenant-b.secret" --apply)"
tenant_b_secret="$(<"${fixture_dir}/tenant-b.secret")"

port="$(python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
)"
"${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port}" >"${fixture_dir}/server.log" 2>&1 &
server_pid="$!"
for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${port}/health" >/dev/null 2>&1; then break; fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then
    sed -n '1,160p' "${fixture_dir}/server.log"
    exit 1
  fi
  sleep 0.05
done

post_report() {
  local report_type="$1"
  local secret="$2"
  local body_file="$3"
  local output_file="$4"
  curl --silent --output "${output_file}" --write-out '%{http_code}' \
    -H "Authorization: Bearer ${secret}" -H 'Content-Type: application/json' \
    -H "X-Request-Id: feedback-${report_type}" --data-binary "@${body_file}" \
    "http://127.0.0.1:${port}/v1/feedback/${report_type}"
}

unauthorized_status="$(curl --silent --output "${fixture_dir}/unauthorized.json" --write-out '%{http_code}' -H 'Content-Type: application/json' --data-binary "@${fixture_dir}/dsn.json" "http://127.0.0.1:${port}/v1/feedback/dsn")"
test "${unauthorized_status}" = "401"
rg -q 'EMAIL_AUTH_REQUIRED' "${fixture_dir}/unauthorized.json"

denied_status="$(post_report dsn "${limited_secret}" "${fixture_dir}/dsn.json" "${fixture_dir}/denied.json")"
test "${denied_status}" = "403"
rg -q 'EMAIL_AUTH_SCOPE_DENIED' "${fixture_dir}/denied.json"

printf '%s' '{"artifact_base64":"%%%","format":"text"}' >"${fixture_dir}/invalid-base64.json"
invalid_status="$(post_report dsn "${feedback_secret}" "${fixture_dir}/invalid-base64.json" "${fixture_dir}/invalid-base64-result.json")"
test "${invalid_status}" = "422"
rg -q 'EMAIL_FEEDBACK_BASE64_INVALID' "${fixture_dir}/invalid-base64-result.json"

printf '%s' '{"artifact_base64":"eA==","format":"zip"}' >"${fixture_dir}/invalid-format.json"
format_status="$(post_report dsn "${feedback_secret}" "${fixture_dir}/invalid-format.json" "${fixture_dir}/invalid-format-result.json")"
test "${format_status}" = "422"
rg -q 'EMAIL_FEEDBACK_FORMAT_INVALID' "${fixture_dir}/invalid-format-result.json"

python3 - "${fixture_dir}/dsn.json" "${fixture_dir}/tenant-override.json" <<'PY'
import json
import pathlib
import sys
payload = json.loads(pathlib.Path(sys.argv[1]).read_text())
payload["tenant_id"] = "tenant-b"
pathlib.Path(sys.argv[2]).write_text(json.dumps(payload, sort_keys=True, separators=(",", ":")))
PY
tenant_override_status="$(post_report dsn "${feedback_secret}" "${fixture_dir}/tenant-override.json" "${fixture_dir}/tenant-override-result.json")"
test "${tenant_override_status}" = "422"
rg -q 'EMAIL_FEEDBACK_INPUT_INVALID' "${fixture_dir}/tenant-override-result.json"

dsn_status="$(post_report dsn "${feedback_secret}" "${fixture_dir}/dsn.json" "${fixture_dir}/dsn-result.json")"
test "${dsn_status}" = "201"
rg -q '"inserted":1|"inserted": 1' "${fixture_dir}/dsn-result.json"
rg -q 'EMAIL_BOUNCE_HARD_ADDRESS' "${fixture_dir}/dsn-result.json"
dsn_evidence="$(find "${KUJO_EMAIL_STATE_DIR}/evidence/feedback" -type f -name '*.dsn' -print -quit)"
chmod 0644 "${dsn_evidence}"
dsn_unsafe_status="$(post_report dsn "${feedback_secret}" "${fixture_dir}/dsn.json" "${fixture_dir}/dsn-unsafe.json")"
test "${dsn_unsafe_status}" = "500"
rg -q 'EMAIL_FEEDBACK_EVIDENCE_WRITE_FAILED' "${fixture_dir}/dsn-unsafe.json"
chmod 0600 "${dsn_evidence}"
dsn_replay_status="$(post_report dsn "${feedback_secret}" "${fixture_dir}/dsn.json" "${fixture_dir}/dsn-replay.json")"
test "${dsn_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${fixture_dir}/dsn-replay.json"

arf_status="$(post_report arf "${feedback_secret}" "${fixture_dir}/arf.json" "${fixture_dir}/arf-result.json")"
test "${arf_status}" = "201"
rg -q '"inserted":1|"inserted": 1' "${fixture_dir}/arf-result.json"
rg -q '"recipient_address_included":false|"recipient_address_included": false' "${fixture_dir}/arf-result.json"
if rg -q 'arf-recipient@example.net' "${fixture_dir}/arf-result.json"; then exit 1; fi
arf_replay_status="$(post_report arf "${feedback_secret}" "${fixture_dir}/arf.json" "${fixture_dir}/arf-replay.json")"
test "${arf_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${fixture_dir}/arf-replay.json"

dmarc_failure_status="$(post_report dmarc-failure "${feedback_secret}" "${fixture_dir}/dmarc-failure.json" "${fixture_dir}/dmarc-failure-result.json")"
test "${dmarc_failure_status}" = "201"
rg -q '"rfc":9991|"rfc": 9991' "${fixture_dir}/dmarc-failure-result.json"
rg -q '"suppression_action":"none"|"suppression_action": "none"' "${fixture_dir}/dmarc-failure-result.json"
dmarc_failure_replay_status="$(post_report dmarc-failure "${feedback_secret}" "${fixture_dir}/dmarc-failure.json" "${fixture_dir}/dmarc-failure-replay.json")"
test "${dmarc_failure_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${fixture_dir}/dmarc-failure-replay.json"

tls_status="$(post_report tls-rpt "${feedback_secret}" "${fixture_dir}/tls-rpt.json" "${fixture_dir}/tls-result.json")"
test "${tls_status}" = "201"
rg -q '"failure_details_inserted":1|"failure_details_inserted": 1' "${fixture_dir}/tls-result.json"
tls_replay_status="$(post_report tls-rpt "${feedback_secret}" "${fixture_dir}/tls-rpt.json" "${fixture_dir}/tls-replay.json")"
test "${tls_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${fixture_dir}/tls-replay.json"

dmarc_status="$(post_report dmarc "${feedback_secret}" "${fixture_dir}/dmarc.json" "${fixture_dir}/dmarc-result.json")"
test "${dmarc_status}" = "201"
rg -q '"input_format":"gzip"|"input_format": "gzip"' "${fixture_dir}/dmarc-result.json"
rg -q '"records_inserted":2|"records_inserted": 2' "${fixture_dir}/dmarc-result.json"
if rg -q '<feedback>|<record>' "${fixture_dir}/dmarc-result.json"; then exit 1; fi
dmarc_replay_status="$(post_report dmarc "${feedback_secret}" "${fixture_dir}/dmarc.json" "${fixture_dir}/dmarc-replay.json")"
test "${dmarc_replay_status}" = "200"
rg -q '"idempotent_replay":true|"idempotent_replay": true' "${fixture_dir}/dmarc-replay.json"

cross_tenant_status="$(post_report dmarc "${tenant_b_secret}" "${fixture_dir}/dmarc.json" "${fixture_dir}/cross-tenant.json")"
test "${cross_tenant_status}" = "422"
rg -q 'EMAIL_DMARC_REPORT_DOMAIN_BINDING_INVALID' "${fixture_dir}/cross-tenant.json"

unknown_status="$(post_report unknown "${feedback_secret}" "${fixture_dir}/dsn.json" "${fixture_dir}/unknown.json")"
test "${unknown_status}" = "404"
rg -q 'EMAIL_FEEDBACK_TYPE_INVALID' "${fixture_dir}/unknown.json"

for response in "${fixture_dir}"/*-result.json "${fixture_dir}"/*-replay.json; do
  rg -q '"raw_included":false|"raw_included": false|EMAIL_FEEDBACK_' "${response}"
  if rg -q "${feedback_secret}" "${response}"; then exit 1; fi
done

test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM bounces;')" = "1"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM complaints;')" = "1"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM dmarc_failure_reports;')" = "1"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM tls_reports;')" = "1"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM dmarc_reports;')" = "1"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM messages WHERE id='${dsn_message_id}';")" = "BOUNCED"
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT state FROM messages WHERE id='${arf_message_id}';")" = "SUPPRESSED"
test "$(find "${KUJO_EMAIL_STATE_DIR}/evidence" -type f | wc -l | tr -d ' ')" = "5"
while IFS= read -r evidence_file; do
  test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${evidence_file}")" = "600"
done < <(find "${KUJO_EMAIL_STATE_DIR}/evidence" -type f -print)

echo "authenticated feedback API integration tests: 57 passed"
