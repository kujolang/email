#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KUJO="${KUJO:-${ROOT}/../kujo/target/debug/kujo}"
DB_NAME="kujo_email_cluster_test_${$}"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster.XXXXXX")"
URL_FILE="${TMP_ROOT}/database.url"
cleanup() {
  dropdb --if-exists "${DB_NAME}" >/dev/null 2>&1 || true
  rm -rf "${TMP_ROOT}"
}
trap cleanup EXIT

command -v createdb >/dev/null
command -v dropdb >/dev/null
command -v psql >/dev/null
test -x "${KUJO}"
createdb "${DB_NAME}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${DB_NAME}" >"${URL_FILE}"
chmod 0600 "${URL_FILE}"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${URL_FILE}"
export KUJO_EMAIL_ENV="test"
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE="1"

# A failed migration must leave neither its version nor later tables behind.
psql -d "${DB_NAME}" -v ON_ERROR_STOP=1 -c 'CREATE TABLE email_cluster_configs (broken INTEGER)' >/dev/null
failed="$(${KUJO} run "${ROOT}/tests/cluster_init_fixture.kujo" --allow-fs --allow-env --allow-db)"
python3 -c 'import json,sys; value=json.load(sys.stdin); assert value["code"] == "EMAIL_CLUSTER_MIGRATION_FAILED"' <<<"${failed}"
test "$(psql -d "${DB_NAME}" -Atc "SELECT COUNT(*) FROM email_cluster_migrations")" = "0"
test "$(psql -d "${DB_NAME}" -Atc "SELECT to_regclass('email_cluster_nodes') IS NULL")" = "t"
psql -d "${DB_NAME}" -v ON_ERROR_STOP=1 -c 'DROP TABLE email_cluster_configs' >/dev/null

# Two independent processes serialize initialization through the advisory lock.
${KUJO} run "${ROOT}/tests/cluster_init_fixture.kujo" --allow-fs --allow-env --allow-db >"${TMP_ROOT}/init-a.json" &
pid_a=$!
${KUJO} run "${ROOT}/tests/cluster_init_fixture.kujo" --interpreter --allow-fs --allow-env --allow-db >"${TMP_ROOT}/init-b.json" &
pid_b=$!
wait "${pid_a}"
wait "${pid_b}"
python3 - "${TMP_ROOT}/init-a.json" "${TMP_ROOT}/init-b.json" <<'PY'
import json, sys
for path in sys.argv[1:]:
    with open(path, encoding="utf-8") as handle:
        value = json.load(handle)
    assert value["ok"] and value["code"] == "EMAIL_CLUSTER_SCHEMA_CURRENT"
PY

${KUJO} run "${ROOT}/tests/cluster_setup_test.kujo" --allow-fs --allow-env --allow-db

# Eight processes race for eight rows; each row and worker must be unique.
pids=()
for index in $(seq 1 8); do
  if (( index % 2 == 0 )); then
    KUJO_EMAIL_CLUSTER_NODE="node-${index}" ${KUJO} run "${ROOT}/tests/cluster_lease_worker.kujo" --interpreter --allow-fs --allow-env --allow-db >"${TMP_ROOT}/lease-${index}.json" &
  else
    KUJO_EMAIL_CLUSTER_NODE="node-${index}" ${KUJO} run "${ROOT}/tests/cluster_lease_worker.kujo" --allow-fs --allow-env --allow-db >"${TMP_ROOT}/lease-${index}.json" &
  fi
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "${pid}"; done
python3 - "${TMP_ROOT}" <<'PY'
import glob, json, os, sys
values=[]
for path in sorted(glob.glob(os.path.join(sys.argv[1], "lease-*.json"))):
    with open(path, encoding="utf-8") as handle:
        values.append(json.load(handle))
assert len(values) == 8
assert all(value["ok"] and value["leased"] for value in values)
assert len({value["entry"]["message_id"] for value in values}) == 8
assert len({value["entry"]["lease_owner"] for value in values}) == 8
assert all(value["secret_material_included"] is False for value in values)
PY

${KUJO} run "${ROOT}/tests/cluster_finalize_test.kujo" --allow-fs --allow-env --allow-db
${KUJO} run "${ROOT}/tests/cluster_delivery_result_test.kujo" --allow-fs --allow-env --allow-db

drain_plan="$(${KUJO} run "${ROOT}/src/main.kujo" cluster node drain --database-url-file "${URL_FILE}" --node node-v2 --now-epoch 1400 --allow-fs --allow-env --allow-db 2>/dev/null)"
drain_hash="$(python3 -c 'import json,sys; value=json.load(sys.stdin); assert value["ok"] and value["command"] == "cluster.node.drain.plan" and not value["data"]["mutation_applied"]; print(value["data"]["plan_hash"])' <<<"${drain_plan}")"
test "$(psql -d "${DB_NAME}" -Atc "SELECT state FROM email_cluster_nodes WHERE node_id='node-v2'")" = "ACTIVE"
wrong_plan="$(${KUJO} run "${ROOT}/src/main.kujo" cluster node drain --database-url-file "${URL_FILE}" --node node-v2 --now-epoch 1400 --plan-hash em_cluster_plan_wrong --apply --allow-fs --allow-env --allow-db 2>/dev/null)"
python3 -c 'import json,sys; value=json.load(sys.stdin); assert not value["ok"] and value["data"]["code"] == "EMAIL_CLUSTER_PLAN_HASH_MISMATCH" and not value["data"]["mutation_applied"]' <<<"${wrong_plan}"
test "$(psql -d "${DB_NAME}" -Atc "SELECT state FROM email_cluster_nodes WHERE node_id='node-v2'")" = "ACTIVE"
drained="$(${KUJO} run "${ROOT}/src/main.kujo" cluster node drain --database-url-file "${URL_FILE}" --node node-v2 --now-epoch 1400 --plan-hash "${drain_hash}" --apply --allow-fs --allow-env --allow-db 2>/dev/null)"
python3 -c 'import json,sys; value=json.load(sys.stdin); assert value["ok"] and value["data"]["mutation_applied"] and value["data"]["node"]["state"] == "DRAINING"' <<<"${drained}"
activate_plan="$(${KUJO} run "${ROOT}/src/main.kujo" cluster node activate --database-url-file "${URL_FILE}" --node node-v2 --now-epoch 1401 --allow-fs --allow-env --allow-db 2>/dev/null)"
activate_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${activate_plan}")"
activated="$(${KUJO} run "${ROOT}/src/main.kujo" cluster node activate --database-url-file "${URL_FILE}" --node node-v2 --now-epoch 1401 --plan-hash "${activate_hash}" --apply --allow-fs --allow-env --allow-db 2>/dev/null)"
python3 -c 'import json,sys; value=json.load(sys.stdin); assert value["ok"] and value["data"]["mutation_applied"] and value["data"]["node"]["state"] == "ACTIVE"' <<<"${activated}"

${KUJO} run "${ROOT}/src/main.kujo" cluster status --database-url-file "${URL_FILE}" --allow-fs --allow-env --allow-db 2>/dev/null >"${TMP_ROOT}/status.json"
python3 - "${ROOT}" "${TMP_ROOT}/status.json" <<'PY'
import json, pathlib, sys
import jsonschema
root=pathlib.Path(sys.argv[1])
with open(sys.argv[2], encoding="utf-8") as handle:
    value=json.load(handle)
with open(root / "schemas/cli-envelope.schema.json", encoding="utf-8") as handle:
    jsonschema.validate(value, json.load(handle))
with open(root / "schemas/cluster.schema.json", encoding="utf-8") as handle:
    jsonschema.validate(value["data"], json.load(handle))
assert value["data"]["storage_backend"] == "postgresql"
assert value["data"]["body_storage_backend"] == "shared-filesystem-cas"
assert value["data"]["content_lifecycle_backend"] == "postgresql-reference-ledger"
assert "postgresql://" not in json.dumps(value)
PY

# Production CLI refuses unsafe URL files and never emits the URL.
chmod 0644 "${URL_FILE}"
unsafe="$(${KUJO} run "${ROOT}/src/main.kujo" cluster status --database-url-file "${URL_FILE}" --allow-fs --allow-env --allow-db 2>/dev/null)"
python3 -c 'import json,sys; value=json.load(sys.stdin); assert not value["ok"]; assert value["data"]["code"] == "EMAIL_CLUSTER_DATABASE_URL_FILE_UNSAFE"; assert "postgresql://" not in json.dumps(value)' <<<"${unsafe}"

echo "postgres cluster integration: passed"
