#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_blob_${PPID}_$$"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-blob.XXXXXX")"
url_file="${fixture_dir}/database.url"

cleanup() {
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

command -v createdb >/dev/null
command -v dropdb >/dev/null
command -v psql >/dev/null
command -v jq >/dev/null
test -x "${kujo_bin}"

createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"

export KUJO_EMAIL_ENV=test
export KUJO="${kujo_bin}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/active-cas"
backup_root="${fixture_dir}/backup-cas"

"${kujo_bin}" run "${repo_dir}/tests/cluster_blob_lifecycle_setup.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/setup.json"
jq -e '.ok and .schema_version == 8 and (.submissions | length) == 2' "${fixture_dir}/setup.json" >/dev/null
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_objects WHERE state='ACTIVE'")" = "4"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_references WHERE state='ACTIVE'")" = "4"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_feedback_blob_references WHERE state='ACTIVE'")" = "1"
test "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob' | wc -l | tr -d ' ')" = "5"

psql -d "${db_name}" -v ON_ERROR_STOP=1 -c "UPDATE email_cluster_queue SET state='DELIVERED',reason_code='EMAIL_REMOTE_ACCEPTED' WHERE message_id='message-a'; UPDATE email_cluster_recipients SET state='DELIVERED' WHERE message_id='message-a';" >/dev/null

collect_plan_cmd=("${repo_dir}/bin/kujo-email" cluster blob collect --database-url-file "${url_file}" --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --now-epoch 2000000000 --retention-seconds 3600 --max-actions 10)
"${collect_plan_cmd[@]}" >"${fixture_dir}/collect-plan-a.json"
"${collect_plan_cmd[@]}" >"${fixture_dir}/collect-plan-b.json"
cmp "${fixture_dir}/collect-plan-a.json" "${fixture_dir}/collect-plan-b.json"
"${kujo_bin}" run "${repo_dir}/src/main.kujo" cluster blob collect --database-url-file "${url_file}" --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --now-epoch 2000000000 --retention-seconds 3600 --max-actions 10 --interpreter --allow-fs --allow-env --allow-db 2>/dev/null >"${fixture_dir}/collect-plan-interpreter.json"
cmp "${fixture_dir}/collect-plan-a.json" "${fixture_dir}/collect-plan-interpreter.json"
jq -e '.ok and .command == "cluster.blob.collect.plan" and .data.summary.release_references == 2 and .data.summary.orphan_files_scanned == 5 and .data.summary.orphan_deletes == 1 and (.data.plan.actions | length) == 4 and (.data.plan.actions | map(select(.action == "DELETE_OBJECT")) | length) == 1 and (.data.plan.actions | map(select(.action == "DELETE_ORPHAN")) | length) == 1 and .data.secret_material_included == false' "${fixture_dir}/collect-plan-a.json" >/dev/null
collect_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/collect-plan-a.json")"
"${collect_plan_cmd[@]}" --plan-hash wrong --apply >"${fixture_dir}/collect-wrong.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_BLOB_COLLECTION_PLAN_MISMATCH"' "${fixture_dir}/collect-wrong.json" >/dev/null

KUJO_EMAIL_CLUSTER_BLOB_FAULT_AFTER_PLAN=1 "${collect_plan_cmd[@]}" --plan-hash "${collect_hash}" --apply >"${fixture_dir}/collect-fault.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_BLOB_FAULT_AFTER_PLAN" and .data.pending_reconciliation == 2' "${fixture_dir}/collect-fault.json" >/dev/null
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_objects WHERE state='COLLECTION_PENDING'")" = "1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_collection_receipts WHERE state='PLANNED'")" = "2"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_references WHERE state='RELEASED'")" = "2"

"${collect_plan_cmd[@]}" >"${fixture_dir}/collect-reconcile-plan.json"
jq -e '.ok and .data.summary.pending_reconciliations == 2 and (.data.plan.actions | length) == 2 and (.data.plan.actions | map(.action) | sort) == ["RECONCILE_DELETE","RECONCILE_ORPHAN_DELETE"]' "${fixture_dir}/collect-reconcile-plan.json" >/dev/null
reconcile_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/collect-reconcile-plan.json")"
"${collect_plan_cmd[@]}" --plan-hash "${reconcile_hash}" --apply >"${fixture_dir}/collect-reconciled.json"
jq -e '.ok and .data.applied and (.data.receipts | length) == 2 and (.data.receipts | all(.state == "DELETED"))' "${fixture_dir}/collect-reconciled.json" >/dev/null
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_objects WHERE state='ACTIVE'")" = "3"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_feedback_blob_references WHERE state='ACTIVE'")" = "1"
test "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob' | wc -l | tr -d ' ')" = "3"

backup_plan_cmd=("${repo_dir}/bin/kujo-email" cluster blob backup --database-url-file "${url_file}" --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --backup-root "${backup_root}" --now-epoch 1700005100)
"${backup_plan_cmd[@]}" >"${fixture_dir}/backup-plan.json"
jq -e '.ok and .command == "cluster.blob.backup.plan" and .data.plan.object_count == 3 and .data.secret_material_included == false' "${fixture_dir}/backup-plan.json" >/dev/null
backup_plan_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/backup-plan.json")"
"${backup_plan_cmd[@]}" --plan-hash "${backup_plan_hash}" --apply >"${fixture_dir}/backup.json"
jq -e '.ok and .data.applied and .data.object_count == 3 and .data.path_material_included == false' "${fixture_dir}/backup.json" >/dev/null
backup_id="$(jq -r '.data.backup_id' "${fixture_dir}/backup.json")"
test "$(find "${backup_root}/objects" -type f -name '*.blob' | wc -l | tr -d ' ')" = "3"
test -f "${backup_root}/manifests/${backup_id}.json"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${backup_root}/manifests/${backup_id}.json")" = "600"
python3 - "${repo_dir}/schemas/cluster-blob-backup.schema.json" "${backup_root}/manifests/${backup_id}.json" <<'PY'
import json,jsonschema,sys
jsonschema.validate(json.load(open(sys.argv[2])),json.load(open(sys.argv[1])))
PY

"${kujo_bin}" run "${repo_dir}/tests/cluster_blob_loss_fixture.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/loss.json"
jq -e '.ok and .deleted == 3' "${fixture_dir}/loss.json" >/dev/null
test "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob' | wc -l | tr -d ' ')" = "0"

restore_plan_cmd=("${repo_dir}/bin/kujo-email" cluster blob restore --database-url-file "${url_file}" --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --backup-root "${backup_root}" --backup-id "${backup_id}" --now-epoch 1700005200)
"${restore_plan_cmd[@]}" >"${fixture_dir}/restore-plan.json"
jq -e '.ok and .command == "cluster.blob.restore.plan" and .data.secret_material_included == false' "${fixture_dir}/restore-plan.json" >/dev/null
restore_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/restore-plan.json")"
"${restore_plan_cmd[@]}" --plan-hash "${restore_hash}" --apply >"${fixture_dir}/restore.json"
jq -e '.ok and .data.applied and .data.restored == 3 and .data.verified_active_objects == 3 and .data.path_material_included == false' "${fixture_dir}/restore.json" >/dev/null
test "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob' | wc -l | tr -d ' ')" = "3"

psql -d "${db_name}" -v ON_ERROR_STOP=1 -c "UPDATE email_cluster_queue SET state='DELIVERED',reason_code='EMAIL_REMOTE_ACCEPTED' WHERE message_id='message-b'; UPDATE email_cluster_recipients SET state='DELIVERED' WHERE message_id='message-b';" >/dev/null
collect_final_cmd=("${repo_dir}/bin/kujo-email" cluster blob collect --database-url-file "${url_file}" --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --now-epoch 2000004000 --retention-seconds 3600 --max-actions 10)
"${collect_final_cmd[@]}" >"${fixture_dir}/collect-final-plan.json"
jq -e '.ok and .data.summary.release_references == 3 and (.data.plan.actions | map(select(.action == "RELEASE_FEEDBACK_REFERENCE")) | length) == 1' "${fixture_dir}/collect-final-plan.json" >/dev/null
final_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/collect-final-plan.json")"
"${collect_final_cmd[@]}" --plan-hash "${final_hash}" --apply >"${fixture_dir}/collect-final.json"
if ! jq -e '.ok and .data.applied and .data.summary.release_references == 3 and (.data.receipts | length) == 3' "${fixture_dir}/collect-final.json" >/dev/null; then
  jq . "${fixture_dir}/collect-final.json"
  exit 1
fi
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_references WHERE state='ACTIVE'")" = "0"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_feedback_blob_references WHERE state='ACTIVE'")" = "0"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_feedback_blob_references WHERE state='RELEASED'")" = "1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_objects WHERE state='DELETED'")" = "4"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_blob_collection_receipts WHERE state='DELETED'")" = "5"
test "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob' | wc -l | tr -d ' ')" = "0"

for output in collect-plan-a collect-wrong collect-fault collect-reconcile-plan collect-reconciled backup-plan backup restore-plan restore collect-final; do
  ! rg -qi 'shared terminal|manifest-a|manifest-b|database\.url|active-cas|backup-cas|postgresql://' "${fixture_dir}/${output}.json"
done
python3 - "${repo_dir}/schemas/cluster-blob-lifecycle.schema.json" "${fixture_dir}" <<'PY'
import json,jsonschema,pathlib,sys
schema=json.load(open(sys.argv[1]))
for path in pathlib.Path(sys.argv[2]).glob('*.json'):
    if path.name.startswith(('collect-','backup','restore')):
        value=json.load(open(path))
        if 'data' in value and value['data'].get('schema') == 'dev.kujolang.email.cluster-blob-lifecycle.v1':
            jsonschema.validate(value['data'],schema)
PY

echo "postgres cluster shared blob lifecycle: passed"
