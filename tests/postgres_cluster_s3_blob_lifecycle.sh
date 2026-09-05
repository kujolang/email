#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_s3_blob_${PPID}_$$"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-s3-blob.XXXXXX")"
url_file="${fixture_dir}/database.url"
server_pid=""

cleanup() {
  if [[ -n "${server_pid}" ]]; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

command -v createdb >/dev/null
command -v dropdb >/dev/null
command -v psql >/dev/null
command -v jq >/dev/null
test -x "${kujo_bin}"

mkdir -m 700 "${fixture_dir}/remote" "${fixture_dir}/cache"
credentials_file="${fixture_dir}/credentials.json"
config_file="${fixture_dir}/s3-config.json"
port_file="${fixture_dir}/port.json"
printf '%s\n' '{"access_key_id":"AKIDEXAMPLE","secret_access_key":"wJalrXUtnFEMI_K7MDENG_bPxRfiCYEXAMPLEKEY","session_token":""}' >"${credentials_file}"
chmod 600 "${credentials_file}"
python3 "${repo_dir}/tests/s3_fixture_server.py" "${fixture_dir}/remote" "${port_file}" >"${fixture_dir}/server.stdout" 2>"${fixture_dir}/server.stderr" &
server_pid=$!
for _ in $(seq 1 100); do
  [[ -s "${port_file}" ]] && break
  kill -0 "${server_pid}" 2>/dev/null || { sed -n '1,120p' "${fixture_dir}/server.stderr" >&2; exit 1; }
  sleep 0.05
done
[[ -s "${port_file}" ]] || { echo "S3 fixture did not become ready" >&2; exit 1; }
port="$(jq -er '.port' "${port_file}")"
jq -n --arg endpoint "http://127.0.0.1:${port}" --arg credentials "${credentials_file}" --arg cache "${fixture_dir}/cache" \
  '{schema:"dev.kujolang.email.s3-store-config.v1",endpoint:$endpoint,region:"us-east-1",bucket:"kujo-email-fixture",prefix:"kujo-email",credential_file:$credentials,cache_directory:$cache,destination_policy:"default",timeout_ms:5000,fixture_http:true}' >"${config_file}"
chmod 600 "${config_file}"

createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"

export KUJO_EMAIL_ENV=test
export KUJO="${kujo_bin}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_ALLOW_S3_FIXTURE=1
export KUJO_EMAIL_S3_NOW_EPOCH=1700000000
export KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_SHARED_BLOB_DIR="s3-config:${config_file}"

"${kujo_bin}" run "${repo_dir}/tests/cluster_blob_lifecycle_setup.kujo" \
  --untrusted --allow-fs-read --allow-fs-write --allow-fs-delete --allow-env-read --allow-database --allow-net-client --allow-clock \
  >"${fixture_dir}/setup.json"
jq -e '.ok and .schema_version == 8 and (.submissions | length) == 2' "${fixture_dir}/setup.json" >/dev/null
test "$(find "${fixture_dir}/remote" -type f -name '*.blob' | wc -l | tr -d ' ')" = "5"

psql -d "${db_name}" -v ON_ERROR_STOP=1 -c "UPDATE email_cluster_queue SET state='DELIVERED',reason_code='EMAIL_REMOTE_ACCEPTED' WHERE message_id='message-a'; UPDATE email_cluster_recipients SET state='DELIVERED' WHERE message_id='message-a';" >/dev/null

collect_cmd=("${repo_dir}/bin/kujo-email" cluster blob collect --database-url-file "${url_file}" --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --now-epoch 2000000000 --retention-seconds 3600 --max-actions 10)
"${collect_cmd[@]}" >"${fixture_dir}/plan-a.json"
"${collect_cmd[@]}" >"${fixture_dir}/plan-b.json"
cmp "${fixture_dir}/plan-a.json" "${fixture_dir}/plan-b.json"
if ! jq -e '.ok and .data.summary.orphan_files_scanned == 5 and .data.summary.orphan_deletes == 1 and .data.summary.release_references == 2 and (.data.plan.actions | map(select(.action == "DELETE_OBJECT")) | length) == 1 and (.data.plan.actions | map(select(.action == "DELETE_ORPHAN")) | length) == 1' "${fixture_dir}/plan-a.json" >/dev/null; then
  jq . "${fixture_dir}/plan-a.json"
  exit 1
fi
plan_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/plan-a.json")"
"${collect_cmd[@]}" --plan-hash "${plan_hash}" --apply >"${fixture_dir}/applied.json"
jq -e '.ok and .data.applied and (.data.receipts | length) == 2 and (.data.receipts | all(.state == "DELETED"))' "${fixture_dir}/applied.json" >/dev/null
test "$(find "${fixture_dir}/remote" -type f -name '*.blob' | wc -l | tr -d ' ')" = "3"

psql -d "${db_name}" -v ON_ERROR_STOP=1 -c "UPDATE email_cluster_queue SET state='DELIVERED',reason_code='EMAIL_REMOTE_ACCEPTED' WHERE message_id='message-b'; UPDATE email_cluster_recipients SET state='DELIVERED' WHERE message_id='message-b';" >/dev/null
final_cmd=("${repo_dir}/bin/kujo-email" cluster blob collect --database-url-file "${url_file}" --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --now-epoch 2000004000 --retention-seconds 3600 --max-actions 10)
"${final_cmd[@]}" >"${fixture_dir}/final-plan.json"
jq -e '.ok and .data.summary.release_references == 3 and .data.summary.orphan_files_scanned == 3 and (.data.plan.actions | map(select(.action == "RELEASE_FEEDBACK_REFERENCE")) | length) == 1' "${fixture_dir}/final-plan.json" >/dev/null
final_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/final-plan.json")"
"${final_cmd[@]}" --plan-hash "${final_hash}" --apply >"${fixture_dir}/final.json"
jq -e '.ok and .data.applied and (.data.receipts | length) == 3' "${fixture_dir}/final.json" >/dev/null
test "$(find "${fixture_dir}/remote" -type f -name '*.blob' | wc -l | tr -d ' ')" = "0"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_references WHERE state='ACTIVE'")" = "0"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_feedback_blob_references WHERE state='ACTIVE'")" = "0"

for output in setup plan-a plan-b applied final-plan final; do
  ! rg -qi 'AKIDEXAMPLE|wJalrXU|credentials\.json|s3-config\.json|postgresql://|127\.0\.0\.1' "${fixture_dir}/${output}.json"
done

echo "postgres cluster s3-compatible blob lifecycle: passed"
