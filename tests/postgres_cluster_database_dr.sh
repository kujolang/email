#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
suffix="${PPID}_$$"
source_db="kujo_email_dr_source_${suffix}"
target_db="kujo_email_dr_target_${suffix}"
tamper_db="kujo_email_dr_tamper_${suffix}"
wrong_key_db="kujo_email_dr_wrong_key_${suffix}"
crash_db="kujo_email_dr_crash_${suffix}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-database-dr.XXXXXX")"
source_url_file="${fixture_dir}/source.url"
target_url_file="${fixture_dir}/target.url"
tamper_url_file="${fixture_dir}/tamper.url"
wrong_key_url_file="${fixture_dir}/wrong-key.url"
backup_root="${fixture_dir}/backups"
key_file="${fixture_dir}/backup-key.json"
wrong_key_file="${fixture_dir}/wrong-backup-key.json"
# Resolve the selected installation, including Debian's multi-version wrappers.
# Production still receives exact, non-symlink executable paths.
postgres_tool() {
  python3 - "$1" <<'PY'
import os, shutil, subprocess, sys
name = sys.argv[1]
path = shutil.which(name)
if shutil.which("pg_config"):
    bindir = subprocess.check_output(["pg_config", "--bindir"], text=True).strip()
    candidate = os.path.join(bindir, name)
    if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
        path = candidate
if path is None:
    raise SystemExit("Missing PostgreSQL fixture tool: " + name)
print(os.path.realpath(path))
PY
}
pg_dump_bin="$(postgres_tool pg_dump)"
pg_restore_bin="$(postgres_tool pg_restore)"
psql_bin="$(postgres_tool psql)"
source_service_file="${fixture_dir}/source.pg_service.conf"
target_service_file="${fixture_dir}/target.pg_service.conf"
tamper_service_file="${fixture_dir}/tamper.pg_service.conf"
wrong_key_service_file="${fixture_dir}/wrong-key.pg_service.conf"
crash_url_file="${fixture_dir}/crash.url"
crash_service_file="${fixture_dir}/crash.pg_service.conf"

cleanup() {
  if [[ "${KUJO_EMAIL_TEST_KEEP:-0}" == "1" ]]; then
    printf 'database DR fixture retained: %s (%s %s %s %s %s)\n' "${fixture_dir}" "${source_db}" "${target_db}" "${tamper_db}" "${wrong_key_db}" "${crash_db}" >&2
    return
  fi
  dropdb --if-exists "${source_db}" >/dev/null 2>&1 || true
  dropdb --if-exists "${target_db}" >/dev/null 2>&1 || true
  dropdb --if-exists "${tamper_db}" >/dev/null 2>&1 || true
  dropdb --if-exists "${wrong_key_db}" >/dev/null 2>&1 || true
  dropdb --if-exists "${crash_db}" >/dev/null 2>&1 || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

for tool in createdb dropdb psql jq python3 "${pg_dump_bin}" "${pg_restore_bin}" "${psql_bin}"; do
  command -v "${tool}" >/dev/null
done
test -x "${kujo_bin}"

createdb "${source_db}"
createdb "${target_db}"
createdb "${tamper_db}"
createdb "${wrong_key_db}"
createdb "${crash_db}"
umask 077
user_name="$(id -un)"
printf 'postgresql://%s@localhost/%s\n' "${user_name}" "${source_db}" >"${source_url_file}"
printf 'postgresql://%s@localhost/%s\n' "${user_name}" "${target_db}" >"${target_url_file}"
printf 'postgresql://%s@localhost/%s\n' "${user_name}" "${tamper_db}" >"${tamper_url_file}"
printf 'postgresql://%s@localhost/%s\n' "${user_name}" "${wrong_key_db}" >"${wrong_key_url_file}"
printf 'postgresql://%s@localhost/%s\n' "${user_name}" "${crash_db}" >"${crash_url_file}"
printf '%s\n' '{"schema":"dev.kujolang.email.cluster-backup-key.v1","key_id":"fixture-primary","key_material":"fixture-only-deterministic-backup-key-material-000000000000000000000000000001"}' >"${key_file}"
printf '%s\n' '{"schema":"dev.kujolang.email.cluster-backup-key.v1","key_id":"fixture-primary","key_material":"fixture-only-deterministic-backup-key-material-000000000000000000000000000002"}' >"${wrong_key_file}"
printf '[kujo_email_dr]\nhost=localhost\nuser=%s\ndbname=%s\nsslmode=disable\n' "${user_name}" "${source_db}" >"${source_service_file}"
printf '[kujo_email_dr]\nhost=localhost\nuser=%s\ndbname=%s\nsslmode=disable\n' "${user_name}" "${target_db}" >"${target_service_file}"
printf '[kujo_email_dr]\nhost=localhost\nuser=%s\ndbname=%s\nsslmode=disable\n' "${user_name}" "${tamper_db}" >"${tamper_service_file}"
printf '[kujo_email_dr]\nhost=localhost\nuser=%s\ndbname=%s\nsslmode=disable\n' "${user_name}" "${wrong_key_db}" >"${wrong_key_service_file}"
printf '[kujo_email_dr]\nhost=localhost\nuser=%s\ndbname=%s\nsslmode=disable\n' "${user_name}" "${crash_db}" >"${crash_service_file}"
chmod 0600 "${source_url_file}" "${target_url_file}" "${tamper_url_file}" "${wrong_key_url_file}" "${crash_url_file}" "${key_file}" "${wrong_key_file}" "${source_service_file}" "${target_service_file}" "${tamper_service_file}" "${wrong_key_service_file}" "${crash_service_file}"
mkdir -m 0700 "${backup_root}"

export KUJO_EMAIL_ENV=test
export KUJO="${kujo_bin}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${source_url_file}"
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/source-cas"

"${kujo_bin}" run "${repo_dir}/tests/cluster_blob_lifecycle_setup.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/setup.json"
jq -e '.ok and .schema_version == 9 and (.submissions | length) == 2' "${fixture_dir}/setup.json" >/dev/null

# Nonempty release authority must survive encrypted backup, including FK order.
# These rows test storage fidelity; authentication is covered by release tests.
psql -v ON_ERROR_STOP=1 -d "${source_db}" >"${fixture_dir}/release-seed.log" <<'SQL'
INSERT INTO email_cluster_reputation_snapshots VALUES ('dr-covered','tenant-a','example.com','all','all','HEALTHY','QUARANTINED','{}','[]','{}',TRUE,'dr-source','{}',1700000000);
INSERT INTO email_cluster_reputation_releases VALUES ('dr-release','tenant-a','example.com','dr-actor','request-hash','plan-hash','Reviewed repair','evidence:dr:release','{"fixture":"release-receipt"}',1700000001);
INSERT INTO email_cluster_reputation_release_coverage VALUES ('dr-covered','dr-release');
SQL

mismatch_cmd=("${repo_dir}/bin/kujo-email" cluster database backup --database-url-file "${source_url_file}" --backup-root "${backup_root}" --encryption-key-file "${key_file}" --pg-dump-bin "${pg_dump_bin}" --psql-bin "${psql_bin}" --pg-service-file "${target_service_file}" --now-epoch 1700010000 --timeout-ms 120000)
"${mismatch_cmd[@]}" >"${fixture_dir}/backup-service-mismatch.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_DR_IDENTITY_MISMATCH"' "${fixture_dir}/backup-service-mismatch.json" >/dev/null

unsafe_tool="${fixture_dir}/unsafe-pg-dump"
printf '#!/usr/bin/env bash\nexit 99\n' >"${unsafe_tool}"
chmod 0777 "${unsafe_tool}"
unsafe_tool_cmd=("${repo_dir}/bin/kujo-email" cluster database backup --database-url-file "${source_url_file}" --backup-root "${backup_root}" --encryption-key-file "${key_file}" --pg-dump-bin "${unsafe_tool}" --psql-bin "${psql_bin}" --pg-service-file "${source_service_file}" --now-epoch 1700010000 --timeout-ms 120000)
"${unsafe_tool_cmd[@]}" >"${fixture_dir}/backup-unsafe-tool.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_BACKUP_INPUT_INVALID"' "${fixture_dir}/backup-unsafe-tool.json" >/dev/null

chmod 0644 "${source_service_file}"
unsafe_service_cmd=("${repo_dir}/bin/kujo-email" cluster database backup --database-url-file "${source_url_file}" --backup-root "${backup_root}" --encryption-key-file "${key_file}" --pg-dump-bin "${pg_dump_bin}" --psql-bin "${psql_bin}" --pg-service-file "${source_service_file}" --now-epoch 1700010000 --timeout-ms 120000)
"${unsafe_service_cmd[@]}" >"${fixture_dir}/backup-unsafe-service.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_DR_SERVICE_FILE_UNSAFE"' "${fixture_dir}/backup-unsafe-service.json" >/dev/null
chmod 0600 "${source_service_file}"
printf 'sslmode=verify-full\nsslrootcert=/not-used-in-fixture\n' >>"${source_service_file}"
"${unsafe_service_cmd[@]}" >"${fixture_dir}/backup-conflicting-service-policy.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_DR_SERVICE_FILE_POLICY_FAILED"' "${fixture_dir}/backup-conflicting-service-policy.json" >/dev/null
printf '[kujo_email_dr]\nhost=localhost\nuser=%s\ndbname=%s\nsslmode=disable\n' "${user_name}" "${source_db}" >"${source_service_file}"
chmod 0600 "${source_service_file}"

psql -d "${source_db}" -v ON_ERROR_STOP=1 -c "UPDATE email_cluster_queue SET state='SENDING' WHERE message_id='message-a'" >/dev/null
"${unsafe_service_cmd[@]}" >"${fixture_dir}/backup-not-quiescent.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_NOT_QUIESCENT" and .data.sending_messages == 1' "${fixture_dir}/backup-not-quiescent.json" >/dev/null
psql -d "${source_db}" -v ON_ERROR_STOP=1 -c "UPDATE email_cluster_queue SET state='QUEUED' WHERE message_id='message-a'" >/dev/null

backup_cmd=("${repo_dir}/bin/kujo-email" cluster database backup --database-url-file "${source_url_file}" --backup-root "${backup_root}" --encryption-key-file "${key_file}" --pg-dump-bin "${pg_dump_bin}" --psql-bin "${psql_bin}" --pg-service-file "${source_service_file}" --now-epoch 1700010000 --timeout-ms 120000)
"${backup_cmd[@]}" >"${fixture_dir}/backup-plan-a.json"
"${backup_cmd[@]}" >"${fixture_dir}/backup-plan-b.json"
cmp "${fixture_dir}/backup-plan-a.json" "${fixture_dir}/backup-plan-b.json"
jq -e '.ok and .command == "cluster.database.backup.plan" and .data.code == "EMAIL_CLUSTER_DATABASE_BACKUP_PLAN_READY" and .data.plan.table_count == 40 and .data.plan.schema_version == 9 and .data.plan.mutation_required and (.data.plan.pg_dump_version_sha256 | length) == 64 and .data.secret_material_included == false' "${fixture_dir}/backup-plan-a.json" >/dev/null
backup_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/backup-plan-a.json")"
"${backup_cmd[@]}" --plan-hash wrong --apply >"${fixture_dir}/backup-wrong-plan.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_BACKUP_PLAN_HASH_MISMATCH" and .data.mutation_applied == false' "${fixture_dir}/backup-wrong-plan.json" >/dev/null
dump_wrapper="${fixture_dir}/pg-dump-complete-pause"
cat >"${dump_wrapper}" <<EOF
#!/usr/bin/env bash
set -euo pipefail
if [[ "\${1:-}" == "--version" ]]; then
  exec "${pg_dump_bin}" "\$@"
fi
"${pg_dump_bin}" "\$@"
raw_path=""
for argument in "\$@"; do
  if [[ "\${argument}" == --file=* ]]; then raw_path="\${argument#--file=}"; fi
done
test -n "\${raw_path}"
printf '%s\n' "\$\$" >"\${raw_path}.wrapper.pid"
sleep 300
EOF
chmod 0700 "${dump_wrapper}"
"${backup_cmd[@]/${pg_dump_bin}/${dump_wrapper}}" --plan-hash "${backup_hash}" --apply >"${fixture_dir}/backup-interrupted.json" &
backup_process="$!"
backup_marker=""
for _ in $(seq 1 300); do
  if [[ -d "${backup_root}/database" ]]; then
    backup_marker="$(find "${backup_root}/database" -maxdepth 1 -type f -name ".*.dump.raw.wrapper.pid" -print -quit)"
  fi
  if [[ -n "${backup_marker}" ]]; then break; fi
  sleep 0.1
done
test -n "${backup_marker}"
kill -9 "${backup_process}"
wait "${backup_process}" 2>/dev/null || true
backup_wrapper_process="$(tr -d '[:space:]' <"${backup_marker}")"
kill -9 "${backup_wrapper_process}" 2>/dev/null || true
"${backup_cmd[@]}" --plan-hash "${backup_hash}" --apply >"${fixture_dir}/backup.json"
jq -e '.ok and .command == "cluster.database.backup" and .data.code == "EMAIL_CLUSTER_DATABASE_BACKUP_COMPLETE" and .data.table_count == 40 and .data.schema_version == 9 and .data.mutation_applied and .data.secret_material_included == false' "${fixture_dir}/backup.json" >/dev/null
backup_id="$(jq -r '.data.backup_id' "${fixture_dir}/backup.json")"
archive="${backup_root}/database/${backup_id}.dump.aead"
manifest="${backup_root}/database/${backup_id}.manifest.json"
test -f "${archive}"
test -f "${manifest}"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${archive}")" = "600"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${manifest}")" = "600"
! rg -a -q 'tenant-a|postgresql://' "${archive}"

restore_cmd=("${repo_dir}/bin/kujo-email" cluster database restore --database-url-file "${target_url_file}" --backup-root "${backup_root}" --backup-id "${backup_id}" --encryption-key-file "${key_file}" --pg-restore-bin "${pg_restore_bin}" --psql-bin "${psql_bin}" --pg-service-file "${target_service_file}" --now-epoch 1700010100 --timeout-ms 120000)
"${restore_cmd[@]}" >"${fixture_dir}/restore-plan-a.json"
"${restore_cmd[@]}" >"${fixture_dir}/restore-plan-b.json"
cmp "${fixture_dir}/restore-plan-a.json" "${fixture_dir}/restore-plan-b.json"
jq -e '.ok and .command == "cluster.database.restore.plan" and .data.plan.table_count == 40 and (.data.plan.pg_restore_version_sha256 | length) == 64 and .data.secret_material_included == false' "${fixture_dir}/restore-plan-a.json" >/dev/null
restore_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/restore-plan-a.json")"
"${restore_cmd[@]}" --plan-hash wrong --apply >"${fixture_dir}/restore-wrong-plan.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_PLAN_HASH_MISMATCH"' "${fixture_dir}/restore-wrong-plan.json" >/dev/null
test "$(psql -d "${target_db}" -Atc "SELECT COUNT(*) FROM pg_catalog.pg_tables WHERE schemaname='public'")" = "0"

wrong_key_cmd=("${repo_dir}/bin/kujo-email" cluster database restore --database-url-file "${wrong_key_url_file}" --backup-root "${backup_root}" --backup-id "${backup_id}" --encryption-key-file "${wrong_key_file}" --pg-restore-bin "${pg_restore_bin}" --psql-bin "${psql_bin}" --pg-service-file "${wrong_key_service_file}" --now-epoch 1700010100 --timeout-ms 120000)
"${wrong_key_cmd[@]}" >"${fixture_dir}/restore-wrong-key.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_BACKUP_INTEGRITY_FAILED"' "${fixture_dir}/restore-wrong-key.json" >/dev/null
test "$(psql -d "${wrong_key_db}" -Atc "SELECT COUNT(*) FROM pg_catalog.pg_tables WHERE schemaname='public'")" = "0"

cp "${archive}" "${fixture_dir}/archive-original"
python3 - "${archive}" <<'PY'
import pathlib,sys
p=pathlib.Path(sys.argv[1])
b=bytearray(p.read_bytes())
b[len(b)//2] ^= 1
p.write_bytes(b)
PY
chmod 0600 "${archive}"
tamper_cmd=("${repo_dir}/bin/kujo-email" cluster database restore --database-url-file "${tamper_url_file}" --backup-root "${backup_root}" --backup-id "${backup_id}" --encryption-key-file "${key_file}" --pg-restore-bin "${pg_restore_bin}" --psql-bin "${psql_bin}" --pg-service-file "${tamper_service_file}" --now-epoch 1700010100 --timeout-ms 120000)
"${tamper_cmd[@]}" >"${fixture_dir}/restore-tamper.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_BACKUP_INTEGRITY_FAILED"' "${fixture_dir}/restore-tamper.json" >/dev/null
test "$(psql -d "${tamper_db}" -Atc "SELECT COUNT(*) FROM pg_catalog.pg_tables WHERE schemaname='public'")" = "0"
mv "${fixture_dir}/archive-original" "${archive}"
chmod 0600 "${archive}"

"${restore_cmd[@]}" --plan-hash "${restore_hash}" --apply >"${fixture_dir}/restore.json"
jq -e '.ok and .command == "cluster.database.restore" and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_COMPLETE" and .data.table_count == 40 and .data.schema_version == 9 and .data.mutation_applied and .data.reconciled == false and .data.secret_material_included == false' "${fixture_dir}/restore.json" >/dev/null

tables="$(psql -d "${source_db}" -Atc "SELECT tablename FROM pg_catalog.pg_tables WHERE schemaname='public' ORDER BY tablename")"
test "$(printf '%s\n' "${tables}" | wc -l | tr -d ' ')" = "40"
while IFS= read -r table; do
  source_count="$(psql -d "${source_db}" -Atc "SELECT COUNT(*) FROM \"${table}\"")"
  target_count="$(psql -d "${target_db}" -Atc "SELECT COUNT(*) FROM \"${table}\"")"
  test "${source_count}" = "${target_count}"
done <<<"${tables}"
for table in email_cluster_reputation_releases email_cluster_reputation_release_coverage email_cluster_reputation_snapshots; do
  test "$(psql -d "${source_db}" -Atc "SELECT row_to_json(t)::text FROM ${table} t ORDER BY 1")" = "$(psql -d "${target_db}" -Atc "SELECT row_to_json(t)::text FROM ${table} t ORDER BY 1")"
done

"${restore_cmd[@]}" --plan-hash "${restore_hash}" --apply >"${fixture_dir}/restore-replay.json"
jq -e '.ok and .data.reconciled and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_COMPLETE"' "${fixture_dir}/restore-replay.json" >/dev/null

complete_receipt="$(find "${backup_root}/database" -maxdepth 1 -type f -name "${backup_id}.restore-*.complete.json" -print -quit)"
test -n "${complete_receipt}"
cp "${complete_receipt}" "${fixture_dir}/complete-receipt-original"
printf '{}\n' >"${complete_receipt}"
chmod 0600 "${complete_receipt}"
"${restore_cmd[@]}" >"${fixture_dir}/restore-invalid-complete-receipt.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_RECEIPT_INVALID"' "${fixture_dir}/restore-invalid-complete-receipt.json" >/dev/null
mv "${fixture_dir}/complete-receipt-original" "${complete_receipt}"
rm "${complete_receipt}"
"${restore_cmd[@]}" >"${fixture_dir}/restore-reconcile-required.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_RECONCILE_REQUIRED" and .data.mutation_applied == false' "${fixture_dir}/restore-reconcile-required.json" >/dev/null
reconcile_hash="$(jq -r '.data.reconcile_plan_hash' "${fixture_dir}/restore-reconcile-required.json")"
reconcile_cmd=("${repo_dir}/bin/kujo-email" cluster database restore-reconcile --database-url-file "${target_url_file}" --backup-root "${backup_root}" --backup-id "${backup_id}" --encryption-key-file "${key_file}" --now-epoch 1700010200)
"${reconcile_cmd[@]}" >"${fixture_dir}/reconcile-plan.json"
jq -e --arg hash "${reconcile_hash}" '.ok and .command == "cluster.database.restore-reconcile.plan" and .data.plan_hash == $hash' "${fixture_dir}/reconcile-plan.json" >/dev/null
"${reconcile_cmd[@]}" --plan-hash "${reconcile_hash}" --apply >"${fixture_dir}/reconciled.json"
jq -e '.ok and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_COMPLETE" and .data.reconciled and .data.mutation_applied' "${fixture_dir}/reconciled.json" >/dev/null

crash_restore_cmd=("${repo_dir}/bin/kujo-email" cluster database restore --database-url-file "${crash_url_file}" --backup-root "${backup_root}" --backup-id "${backup_id}" --encryption-key-file "${key_file}" --pg-restore-bin "${pg_restore_bin}" --psql-bin "${psql_bin}" --pg-service-file "${crash_service_file}" --now-epoch 1700010300 --timeout-ms 120000)
"${crash_restore_cmd[@]}" >"${fixture_dir}/crash-restore-plan.json"
crash_restore_hash="$(jq -r '.data.plan_hash' "${fixture_dir}/crash-restore-plan.json")"
restore_wrapper="${fixture_dir}/pg-restore-commit-pause"
cat >"${restore_wrapper}" <<EOF
#!/usr/bin/env bash
set -euo pipefail
if [[ "\${1:-}" == "--version" || "\${1:-}" == "--list" ]]; then
  exec "${pg_restore_bin}" "\$@"
fi
"${pg_restore_bin}" "\$@"
for argument in "\$@"; do raw_path="\${argument}"; done
printf '%s\n' "\$\$" >"\${raw_path}.wrapper.pid"
sleep 300
EOF
chmod 0700 "${restore_wrapper}"
"${crash_restore_cmd[@]/${pg_restore_bin}/${restore_wrapper}}" --plan-hash "${crash_restore_hash}" --apply >"${fixture_dir}/crash-restore-interrupted.json" &
crash_process="$!"
marker=""
for _ in $(seq 1 300); do
  marker="$(find "${backup_root}/database" -maxdepth 1 -type f -name ".${backup_id}.restore-*.raw.wrapper.pid" -print -quit)"
  if [[ -n "${marker}" ]]; then break; fi
  sleep 0.1
done
test -n "${marker}"
test "$(psql -d "${crash_db}" -Atc "SELECT COUNT(*) FROM pg_catalog.pg_tables WHERE schemaname='public'")" = "40"
kill -9 "${crash_process}"
wait "${crash_process}" 2>/dev/null || true
wrapper_process="$(tr -d '[:space:]' <"${marker}")"
kill -9 "${wrapper_process}" 2>/dev/null || true
crash_fingerprint="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1]).read().strip().encode()).hexdigest())' "${crash_url_file}")"
crash_started_receipt="${backup_root}/database/.${backup_id}.restore-${crash_fingerprint:0:16}.started.json"
test -n "${crash_started_receipt}"
cp "${crash_started_receipt}" "${fixture_dir}/crash-started-original"
printf '{}\n' >"${crash_started_receipt}"
chmod 0600 "${crash_started_receipt}"
"${crash_restore_cmd[@]}" >"${fixture_dir}/crash-invalid-started-receipt.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_RECEIPT_INVALID"' "${fixture_dir}/crash-invalid-started-receipt.json" >/dev/null
mv "${fixture_dir}/crash-started-original" "${crash_started_receipt}"
"${crash_restore_cmd[@]}" >"${fixture_dir}/crash-reconcile-required.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_RECONCILE_REQUIRED"' "${fixture_dir}/crash-reconcile-required.json" >/dev/null
crash_reconcile_hash="$(jq -r '.data.reconcile_plan_hash' "${fixture_dir}/crash-reconcile-required.json")"
crash_reconcile_cmd=("${repo_dir}/bin/kujo-email" cluster database restore-reconcile --database-url-file "${crash_url_file}" --backup-root "${backup_root}" --backup-id "${backup_id}" --encryption-key-file "${key_file}" --now-epoch 1700010400)
"${crash_reconcile_cmd[@]}" --plan-hash "${crash_reconcile_hash}" --apply >"${fixture_dir}/crash-reconciled.json"
jq -e '.ok and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_COMPLETE" and .data.reconciled' "${fixture_dir}/crash-reconciled.json" >/dev/null

nonempty_cmd=("${repo_dir}/bin/kujo-email" cluster database restore --database-url-file "${source_url_file}" --backup-root "${backup_root}" --backup-id "${backup_id}" --encryption-key-file "${key_file}" --pg-restore-bin "${pg_restore_bin}" --psql-bin "${psql_bin}" --pg-service-file "${source_service_file}" --now-epoch 1700010100 --timeout-ms 120000)
"${nonempty_cmd[@]}" >"${fixture_dir}/restore-nonempty.json"
jq -e '.ok == false and .data.code == "EMAIL_CLUSTER_DATABASE_RESTORE_TARGET_NOT_EMPTY" and .data.observed_table_count == 40' "${fixture_dir}/restore-nonempty.json" >/dev/null

for output in backup-service-mismatch backup-unsafe-tool backup-unsafe-service backup-conflicting-service-policy backup-not-quiescent backup-plan-a backup-wrong-plan backup restore-plan-a restore-wrong-plan restore-wrong-key restore-tamper restore restore-replay restore-invalid-complete-receipt restore-reconcile-required reconcile-plan reconciled crash-restore-plan crash-invalid-started-receipt crash-reconcile-required crash-reconciled restore-nonempty; do
  ! rg -qi 'postgresql://|fixture-only-deterministic-backup-key-material|source\.url|target\.url|database-dr\.' "${fixture_dir}/${output}.json"
done
python3 - "${repo_dir}" "${manifest}" "${fixture_dir}" <<'PY'
import json,jsonschema,pathlib,sys
repo=pathlib.Path(sys.argv[1])
jsonschema.validate(json.load(open(sys.argv[2])),json.load(open(repo/'schemas/cluster-database-backup.schema.json')))
result_schema=json.load(open(repo/'schemas/cluster-database-dr-result.schema.json'))
for name in ['backup-plan-a','backup','restore-plan-a','restore','restore-replay','reconcile-plan','reconciled','crash-restore-plan','crash-reconciled']:
    jsonschema.validate(json.load(open(pathlib.Path(sys.argv[3])/(name+'.json')))['data'],result_schema)
PY

echo "postgres cluster database disaster recovery: passed"
