#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
cleanup() { rm -rf "${fixture_dir}"; }
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-03T00:00:00Z"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
db="${KUJO_EMAIL_STATE_DIR}/email.db"
mkdir -p \
  "${KUJO_EMAIL_STATE_DIR}/smtp-spool" \
  "${KUJO_EMAIL_STATE_DIR}/evidence/feedback" \
  "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc-failure" \
  "${KUJO_EMAIL_STATE_DIR}/evidence/tls-rpt" \
  "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc" \
  "${KUJO_EMAIL_STATE_DIR}/provider-evidence"
chmod 700 "${KUJO_EMAIL_STATE_DIR}/smtp-spool" "${KUJO_EMAIL_STATE_DIR}/evidence" \
  "${KUJO_EMAIL_STATE_DIR}/evidence/feedback" "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc-failure" \
  "${KUJO_EMAIL_STATE_DIR}/evidence/tls-rpt" "${KUJO_EMAIL_STATE_DIR}/evidence/dmarc" \
  "${KUJO_EMAIL_STATE_DIR}/provider-evidence"

inbound_path="${KUJO_EMAIL_STATE_DIR}/smtp-spool/em_smtp_spool_aaaaaaaaaaaaaaaaaaaaaaaa.eml"
printf 'retained inbound evidence\r\n' >"${inbound_path}"
inbound_hash="$(shasum -a 256 "${inbound_path}" | cut -d' ' -f1)"

feedback_content='normalized DSN source evidence'
feedback_hash="$(printf '%s' "${feedback_content}" | shasum -a 256 | cut -d' ' -f1)"
feedback_path="${KUJO_EMAIL_STATE_DIR}/evidence/feedback/${feedback_hash}.dsn"
printf '%s' "${feedback_content}" >"${feedback_path}"

failure_content='normalized DMARC failure evidence'
failure_hash="$(printf '%s' "${failure_content}" | shasum -a 256 | cut -d' ' -f1)"
failure_path="${KUJO_EMAIL_STATE_DIR}/evidence/dmarc-failure/${failure_hash}.arf"
printf '%s' "${failure_content}" >"${failure_path}"

tls_content='{"organization-name":"fixture"}'
tls_hash="$(printf '%s' "${tls_content}" | shasum -a 256 | cut -d' ' -f1)"
tls_path="${KUJO_EMAIL_STATE_DIR}/evidence/tls-rpt/${tls_hash}.json"
printf '%s' "${tls_content}" >"${tls_path}"

dmarc_content='<feedback xmlns="urn:ietf:params:xml:ns:dmarc-2.0"/>'
dmarc_hash="$(printf '%s' "${dmarc_content}" | shasum -a 256 | cut -d' ' -f1)"
dmarc_path="${KUJO_EMAIL_STATE_DIR}/evidence/dmarc/${dmarc_hash}.xml"
printf '%s' "${dmarc_content}" >"${dmarc_path}"

provider_path="${KUJO_EMAIL_STATE_DIR}/provider-evidence/em_provider_observation_aaaaaaaaaaaaaaaaaaaaaaaa.json"
fresh_provider_path="${KUJO_EMAIL_STATE_DIR}/provider-evidence/em_provider_observation_bbbbbbbbbbbbbbbbbbbbbbbb.json"
printf '{"domainReputation":"BAD"}' >"${provider_path}"
printf '{"domainReputation":"HIGH"}' >"${fresh_provider_path}"

chmod 600 "${inbound_path}" "${feedback_path}" "${failure_path}" "${tls_path}" \
  "${dmarc_path}" "${provider_path}" "${fresh_provider_path}"
touch -t 202001010000 "${inbound_path}" "${feedback_path}" "${failure_path}" "${tls_path}" \
  "${dmarc_path}" "${provider_path}" "${fresh_provider_path}"

sqlite3 "${db}" <<SQL
INSERT INTO inbound_messages (id,tenant_id,mail_from,recipients_json,peer_address,message_sha256,message_size,raw_path,mime_json,authentication_json,state,received_at)
VALUES ('em_inbound_retention','default','sender@remote.test','["user@example.com"]','192.0.2.1:25','${inbound_hash}',27,'${inbound_path}','{}','{}','RECEIVED','2020-01-01T00:00:00Z');
INSERT INTO bounces (id,tenant_id,message_id,recipient,action,status,category,permanent,reason_code,suppression_action,raw_evidence_ref,created_at)
VALUES ('em_bounce_retention','default','em_message_retention','user@example.com','failed','5.1.1','hard',1,'EMAIL_HARD_BOUNCE','suppress','evidence:feedback:${feedback_hash}','2020-01-01T00:00:00Z');
INSERT INTO dmarc_failure_reports (id,tenant_id,reported_domain,source_ip,identity_alignment_json,parsed_json,raw_evidence_ref,raw_path,created_at)
VALUES ('em_dmarc_failure_retention','default','example.com','192.0.2.2','{}','{}','evidence:dmarc-failure:${failure_hash}','${failure_path}','2020-01-01T00:00:00Z');
INSERT INTO tls_reports (id,tenant_id,external_report_id,organization_name,contact_info,starts_at,ends_at,successful_sessions,failed_sessions,raw_evidence_ref,raw_path,parsed_json,created_at)
VALUES ('em_tls_retention','default','tls-retention','fixture','postmaster@example.com','2020-01-01T00:00:00Z','2020-01-02T00:00:00Z',1,1,'evidence:tls-rpt:${tls_hash}','${tls_path}','{}','2020-01-01T00:00:00Z');
INSERT INTO dmarc_reports (id,tenant_id,external_report_id,organization_name,contact_email,domain,begin_at,end_at,policy_json,summary_json,raw_sha256,artifact_sha256,input_format,archive_entry,raw_evidence_ref,raw_path,created_at)
VALUES ('em_dmarc_retention','default','dmarc-retention','fixture','postmaster@example.com','example.com',1,2,'{}','{}','${dmarc_hash}','${dmarc_hash}','xml','','evidence:dmarc:${dmarc_hash}','${dmarc_path}','2020-01-01T00:00:00Z');
INSERT INTO provider_reputation_observations (id,tenant_id,provider,domain,observed_epoch,fresh_until_epoch,stat_count,normalized_json,raw_evidence_ref,raw_path,created_at)
VALUES ('em_provider_observation_aaaaaaaaaaaaaaaaaaaaaaaa','default','google-postmaster','example.com',100,200,1,'{}','evidence:provider:expired','${provider_path}','2020-01-01T00:00:00Z'),
       ('em_provider_observation_bbbbbbbbbbbbbbbbbbbbbbbb','default','google-postmaster','example.com',101,2100000000,1,'{}','evidence:provider:fresh','${fresh_provider_path}','2020-01-01T00:00:00Z');
SQL

plan="$(${repo_dir}/bin/kujo-email artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
for kind in SMTP_RAW FEEDBACK_REPORT DMARC_FAILURE_REPORT TLS_REPORT DMARC_REPORT PROVIDER_OBSERVATION; do
  rg -q "\"artifact_type\": \"${kind}\"" <<<"${plan}"
done
test "$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["summary"]["selected"])' <<<"${plan}")" = "6"
if rg -q "${fixture_dir}|retained inbound evidence|domainReputation" <<<"${plan}"; then exit 1; fi
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin)["data"]; jsonschema.validate(payload,json.load(open(sys.argv[1])))' "${repo_dir}/schemas/artifact-collection.schema.json" <<<"${plan}"
plan_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${plan}")"

applied="$(${repo_dir}/bin/kujo-email artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20 --plan-hash "${plan_hash}" --apply)"
rg -q 'EMAIL_ARTIFACT_COLLECTION_APPLIED' <<<"${applied}"
test "$(python3 -c 'import json,sys; print(len(json.load(sys.stdin)["data"]["receipts"]))' <<<"${applied}")" = "6"
python3 -c 'import json,jsonschema,sys; payload=json.load(sys.stdin)["data"]; jsonschema.validate(payload,json.load(open(sys.argv[1])))' "${repo_dir}/schemas/artifact-collection.schema.json" <<<"${applied}"

for path in "${inbound_path}" "${feedback_path}" "${failure_path}" "${tls_path}" "${dmarc_path}" "${provider_path}"; do test ! -e "${path}"; done
test -f "${fresh_provider_path}"
test "$(sqlite3 "${db}" "SELECT raw_path='' FROM inbound_messages WHERE id='em_inbound_retention';")" = "1"
test "$(sqlite3 "${db}" "SELECT raw_path='' FROM dmarc_failure_reports WHERE id='em_dmarc_failure_retention';")" = "1"
test "$(sqlite3 "${db}" "SELECT raw_path='' FROM tls_reports WHERE id='em_tls_retention';")" = "1"
test "$(sqlite3 "${db}" "SELECT raw_path='' FROM dmarc_reports WHERE id='em_dmarc_retention';")" = "1"
test "$(sqlite3 "${db}" "SELECT raw_path='' FROM provider_reputation_observations WHERE id='em_provider_observation_aaaaaaaaaaaaaaaaaaaaaaaa';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM bounces WHERE id='em_bounce_retention' AND raw_evidence_ref='evidence:feedback:${feedback_hash}';")" = "1"
test "$(sqlite3 "${db}" "SELECT COUNT(*) FROM artifact_collection_receipts WHERE state='DELETED' AND artifact_type IN ('SMTP_RAW','FEEDBACK_REPORT','DMARC_FAILURE_REPORT','TLS_REPORT','DMARC_REPORT','PROVIDER_OBSERVATION');")" = "6"

clear="$(${repo_dir}/bin/kujo-email artifact collect --now-epoch 2000000000 --terminal-retention-seconds 3600 --orphan-grace-seconds 3600 --max-delete 20)"
test "$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["summary"]["eligible"])' <<<"${clear}")" = "0"

echo "inbound and provider evidence retention tests: 31 passed"
