#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_feedback_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-feedback.XXXXXX")"
url_file="${fixture_dir}/database.url"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

for command in createdb dropdb psql python3 sqlite3 curl; do command -v "${command}" >/dev/null; done
test -x "${kujo_bin}"
createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"

export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=1
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export KUJO_EMAIL_CLUSTER_CONTROL_SETUP=1
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/shared-cas"
export KUJO_EMAIL_ENV=test
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_ALLOW_INSECURE_UNSUBSCRIBE_FIXTURE=1
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=1700000100

"${kujo_bin}" run "${repo_dir}/tests/cluster_http_setup.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/cluster-setup.json"
python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["schema_version"] == 9' "${fixture_dir}/cluster-setup.json"

export KUJO_EMAIL_STATE_DIR="${fixture_dir}/base-state"
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST "${repo_dir}/bin/kujo-email" init example.com >/dev/null
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST "${repo_dir}/bin/kujo-email" unsubscribe configure --base-url https://mail.example.com --apply >/dev/null
key_json="$(env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST "${repo_dir}/bin/kujo-email" unsubscribe key-rotate --secret-output-file "${fixture_dir}/unsubscribe.secret" --apply)"
key_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["key_id"])' <<<"${key_json}")"
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST "${repo_dir}/bin/kujo-email" unsubscribe key-activate --key-id "${key_id}" --now-epoch 1700000000 --apply >/dev/null
printf '%s\n' '{"access_token":"fixture-google-access-token-123456789"}' >"${fixture_dir}/provider-credential.json"
chmod 600 "${fixture_dir}/provider-credential.json"
printf '%s\n' '{"domainStats":[{"metric":"spam_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.004}},{"metric":"spf_success_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.99}},{"metric":"dkim_success_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.98}},{"metric":"dmarc_success_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.97}},{"metric":"inbound_tls_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":1.0}},{"metric":"reject_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.01}},{"metric":"temp_fail_rate","date":{"year":2026,"month":9,"day":1},"value":{"doubleValue":0.12}}]}' >"${fixture_dir}/provider.json"
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST "${repo_dir}/bin/kujo-email" provider add --provider google-postmaster --domain example.com --credential-path "${fixture_dir}/provider-credential.json" --apply >/dev/null
control_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000001)"
control_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${control_plan}")"
control_receipt="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000001 --plan-hash "${control_hash}" --apply)"
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"]; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1
cp -R "${fixture_dir}/base-state" "${fixture_dir}/node-a"
cp -R "${fixture_dir}/base-state" "${fixture_dir}/node-b"

send_message() {
  local state="$1" recipient="$2" kind="$3" idem="$4" extra="${5:-}"
  KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" send --from billing@example.com --to "${recipient}" --kind "${kind}" --subject Cluster --text Body --idempotency-key "${idem}" ${extra}
}

hard_json="$(send_message "${fixture_dir}/node-a" hard@example.net transactional cluster-hard-1)"
hard_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${hard_json}")"
complaint_json="$(send_message "${fixture_dir}/node-b" complaint@example.net transactional cluster-complaint-1)"
complaint_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${complaint_json}")"
marketing_json="$(send_message "${fixture_dir}/node-a" subscriber@example.net marketing cluster-marketing-1 --consent)"
marketing_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${marketing_json}")"

python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/dsn_hard.fixture" "${fixture_dir}/hard.dsn" "${hard_id}" hard@example.net
python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/arf_complaint.fixture" "${fixture_dir}/complaint.arf" "${complaint_id}" complaint@example.net
sqlite3 "${fixture_dir}/node-a/email.db" "INSERT INTO bounces (id,tenant_id,message_id,recipient,action,status,category,permanent,reason_code,suppression_action,raw_evidence_ref,created_at) VALUES ('poison','default','poison','poison@example.net','failed','5.1.1','hard',1,'POISON','none','poison','poison');"

KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" "${repo_dir}/bin/kujo-email" feedback ingest-dsn --file "${fixture_dir}/hard.dsn" --observed-epoch 1700000110 >"${fixture_dir}/dsn-a.json" &
dsn_a_pid="$!"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" feedback ingest-dsn --file "${fixture_dir}/hard.dsn" --observed-epoch 1700000110 >"${fixture_dir}/dsn-b.json" &
dsn_b_pid="$!"
wait "${dsn_a_pid}"
wait "${dsn_b_pid}"
python3 - "${fixture_dir}/dsn-a.json" "${fixture_dir}/dsn-b.json" <<'PY'
import json,sys
values=[json.load(open(path))["data"] for path in sys.argv[1:]]
assert all(v["ok"] and v["code"] == "EMAIL_CLUSTER_DSN_APPLIED" for v in values)
assert sorted(v["inserted"] for v in values) == [0,1]
assert {v["idempotent_replay"] for v in values} == {False,True}
assert len({v["evidence_ref"] for v in values}) == 1
PY
blocked="$(send_message "${fixture_dir}/node-b" hard@example.net transactional cluster-hard-2)"
rg -q 'EMAIL_SUPPRESSED_HARD_BOUNCE' <<<"${blocked}"

arf_json="$(KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" feedback ingest-arf --file "${fixture_dir}/complaint.arf" --observed-epoch 1700000120)"
rg -q 'EMAIL_CLUSTER_COMPLAINT_APPLIED' <<<"${arf_json}"
rg -q '"recipient_address_included": false' <<<"${arf_json}"
complaint_blocked="$(send_message "${fixture_dir}/node-a" complaint@example.net transactional cluster-complaint-2)"
rg -q 'EMAIL_SUPPRESSED_COMPLAINT' <<<"${complaint_blocked}"

provider_sync="$(KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE=1 "${repo_dir}/bin/kujo-email" provider sync --provider google-postmaster --domain example.com --source "${fixture_dir}/provider.json" --observed-epoch 1700000125)"
rg -q 'EMAIL_PROVIDER_OBSERVATION_RECORDED' <<<"${provider_sync}"
rg -q '"authority": "postgresql"' <<<"${provider_sync}"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" provider status --provider google-postmaster --domain example.com >"${fixture_dir}/provider-status.json"
rg -q '"latest_external_reputation": "BAD"' "${fixture_dir}/provider-status.json"
rg -q '"authority": "postgresql"' "${fixture_dir}/provider-status.json"
test "$(sqlite3 "${fixture_dir}/node-a/email.db" 'SELECT COUNT(*) FROM provider_reputation_observations')" = "0"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_provider_observations')" = "1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_feedback_artifacts WHERE report_type='provider'")" = "1"

sqlite3 "${fixture_dir}/node-b/email.db" "DELETE FROM domains;"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" feedback ingest-dmarc --file "${repo_dir}/tests/dmarc_aggregate.fixture.xml" >"${fixture_dir}/dmarc.json"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" feedback ingest-tls-rpt --file "${repo_dir}/tests/fixtures/tls-rpt.json" >"${fixture_dir}/tls.json"
python3 "${repo_dir}/tests/feedback_fixture.py" "${repo_dir}/tests/dmarc_failure.fixture" "${fixture_dir}/failure.arf" unused unused@example.invalid
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" feedback ingest-dmarc-failure --file "${fixture_dir}/failure.arf" >"${fixture_dir}/failure.json"
rg -q 'EMAIL_CLUSTER_DMARC_REPORT_APPLIED' "${fixture_dir}/dmarc.json"
rg -q 'EMAIL_CLUSTER_TLS_REPORT_APPLIED' "${fixture_dir}/tls.json"
rg -q 'EMAIL_CLUSTER_DMARC_FAILURE_APPLIED' "${fixture_dir}/failure.json"

payload_ref="$(psql -d "${db_name}" -Atc "SELECT payload_ref FROM email_cluster_submissions WHERE submission_id='${marketing_id}'")"
payload_sha="${payload_ref#blob:sha256:}"
manifest_path="$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}" -type f -name "${payload_sha}.blob")"
unsubscribe_token="$(python3 -c 'import json,sys,urllib.parse; v=json.load(open(sys.argv[1])); print(urllib.parse.urlparse(v["recipients"][0]["unsubscribe"]["url"]).path.rsplit("/",1)[1])' "${manifest_path}")"
test "${#unsubscribe_token}" = "64"
port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" server start --host 127.0.0.1 --port "${port}" >"${fixture_dir}/server.log" 2>&1 &
server_pid="$!"
for _ in $(seq 1 200); do
  if curl --silent --fail "http://127.0.0.1:${port}/health" >/dev/null 2>&1; then break; fi
  if ! kill -0 "${server_pid}" 2>/dev/null; then sed -n '1,160p' "${fixture_dir}/server.log"; exit 1; fi
  sleep 0.05
done
unsubscribe_status="$(curl --silent --output "${fixture_dir}/unsubscribe.json" --write-out '%{http_code}' -H 'Content-Type: application/x-www-form-urlencoded' --data 'List-Unsubscribe=One-Click' "http://127.0.0.1:${port}/v1/unsubscribe/${unsubscribe_token}")"
if [[ "${unsubscribe_status}" != "200" ]]; then cat "${fixture_dir}/unsubscribe.json"; sed -n '1,160p' "${fixture_dir}/server.log"; fi
test "${unsubscribe_status}" = "200"
rg -q 'EMAIL_UNSUBSCRIBE_APPLIED' "${fixture_dir}/unsubscribe.json"
subscriber_blocked="$(send_message "${fixture_dir}/node-a" subscriber@example.net transactional cluster-subscriber-2)"
rg -q 'EMAIL_SUPPRESSED_UNSUBSCRIBE' <<<"${subscriber_blocked}"

KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-a" "${repo_dir}/bin/kujo-email" feedback list >"${fixture_dir}/list.json"
python3 - "${fixture_dir}/list.json" "${repo_dir}/schemas/cluster-feedback-status.schema.json" <<'PY'
import json,sys
import jsonschema
v=json.load(open(sys.argv[1]))["data"]
jsonschema.validate(v,json.load(open(sys.argv[2])))
assert v["ok"] and v["authority"] == "postgresql"
assert len(v["bounces"]) == len(v["complaints"]) == len(v["dmarc_reports"]) == len(v["dmarc_failure_reports"]) == len(v["tls_reports"]) == 1
assert v["raw_included"] is False and v["secret_material_included"] is False
assert "Body" not in json.dumps(v) and "complaint@example.net" not in json.dumps(v["complaints"])
PY

test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_bounces')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_complaints')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_dmarc_reports')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_tls_reports')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_dmarc_failure_reports')" = "1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_feedback_blob_references WHERE state='ACTIVE'")" = "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_feedback_artifacts')"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_reputation_signals WHERE signal_type IN ('hard_bounces','complaints','unsubscribes')")" = "3"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_suppressions WHERE recipient IN ('hard@example.net','complaint@example.net','subscriber@example.net')")" = "3"
test "$(psql -d "${db_name}" -Atc "SELECT state FROM email_cluster_queue WHERE message_id='${complaint_id}'")" = "SUPPRESSED"
test "$(psql -d "${db_name}" -Atc "SELECT used_epoch FROM email_cluster_unsubscribe_links WHERE message_id='${marketing_id}'")" = "1700000100"
test "$(sqlite3 "${fixture_dir}/node-a/email.db" 'SELECT COUNT(*) FROM bounces')" = "1"
test "$(sqlite3 "${fixture_dir}/node-b/email.db" 'SELECT COUNT(*) FROM bounces')" = "0"

cross_tenant="$(KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-b" "${repo_dir}/bin/kujo-email" feedback ingest-tls-rpt --tenant other --file "${repo_dir}/tests/fixtures/tls-rpt.json")"
rg -q 'EMAIL_TLS_REPORT_DOMAIN_BINDING_INVALID' <<<"${cross_tenant}"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_tls_reports WHERE tenant_id='other'")" = "0"

echo "postgres cluster feedback authority: passed"
