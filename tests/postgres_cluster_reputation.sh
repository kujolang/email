#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_reputation_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-reputation.XXXXXX")"
url_file="${fixture_dir}/database.url"
cleanup() {
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  if [[ "${KEEP_FIXTURE:-0}" == 1 ]]; then printf 'fixture retained: %s\n' "${fixture_dir}" >&2; return; fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT
trap 'printf "postgres cluster reputation failed at line %s\n" "${LINENO}" >&2' ERR

for command in createdb dropdb psql python3 sqlite3; do command -v "${command}" >/dev/null; done
test -x "${kujo_bin}"
createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/shared-cas"
export KUJO_EMAIL_ENV=test
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=100

"${kujo_bin}" run "${repo_dir}/tests/cluster_http_setup.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/cluster-init.json"
"${repo_dir}/bin/kujo-email" init example.com >/dev/null
control_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 2 --now-epoch 100)"
control_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${control_plan}")"
control_receipt="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 2 --now-epoch 100 --plan-hash "${control_hash}" --apply)"
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=2
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"]; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1

KUJO_EMAIL_NOW_EPOCH=101 "${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination all --kind all \
  --attempted 10 --accepted 10 --baseline-rate-per-hour 100 --baseline-concurrency 8 --signal-freshness first --apply >"${fixture_dir}/reputation-warming.json"
KUJO_EMAIL_NOW_EPOCH=102 "${repo_dir}/bin/kujo-email" reputation evaluate --domain example.com --destination all --kind all \
  --attempted 10 --accepted 10 --baseline-rate-per-hour 100 --baseline-concurrency 8 --signal-freshness second --apply >"${fixture_dir}/reputation-healthy.json"
KUJO_EMAIL_NOW_EPOCH=103 "${repo_dir}/bin/kujo-email" warmup evaluate --domain example.com --healthy-windows 2 --policy-ceiling 10 --apply >"${fixture_dir}/warmup.json"
python3 - "${fixture_dir}/reputation-warming.json" "${fixture_dir}/reputation-healthy.json" "${fixture_dir}/warmup.json" <<'PY'
import json,sys
warming,healthy,warmup=(json.load(open(path)) for path in sys.argv[1:])
assert warming["ok"] and warming["data"]["authority"] == "postgresql" and warming["data"]["result"]["state"] == "WARMING"
assert healthy["ok"] and healthy["data"]["authority"] == "postgresql" and healthy["data"]["result"]["state"] == "HEALTHY"
assert warmup["ok"] and warmup["data"]["authority"] == "postgresql" and warmup["data"]["result"]["ceiling_per_hour"] == 10
PY
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM reputation_snapshots')" = 0
test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM warmup_states')" = 0

"${kujo_bin}" run "${repo_dir}/tests/cluster_reputation_setup.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/setup.json"
python3 - "${fixture_dir}/setup.json" "${fixture_dir}/workers.tsv" <<'PY'
import json,sys
value=json.load(open(sys.argv[1]))
assert value["ok"] and len(value["workers"]) == 2 and not value["secret_material_included"]
with open(sys.argv[2],"w",encoding="utf-8") as out:
    for worker in value["workers"]:
        out.write(worker["node_id"] + "\t" + worker["message_id"] + "\n")
PY

pids=()
while IFS=$'\t' read -r node_id message_id; do
  KUJO_EMAIL_CLUSTER_NODE_ID="${node_id}" KUJO_EMAIL_CLUSTER_MESSAGE_ID="${message_id}" \
    "${kujo_bin}" run "${repo_dir}/tests/cluster_reputation_guard_worker.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/${node_id}.json" &
  pids+=("$!")
done <"${fixture_dir}/workers.tsv"
for pid in "${pids[@]}"; do wait "${pid}"; done
python3 - "${fixture_dir}/guard-node-a.json" "${fixture_dir}/guard-node-b.json" <<'PY'
import json,sys
values=[json.load(open(path)) for path in sys.argv[1:]]
assert sum(value["allowed"] for value in values) == 1
assert sorted(value["reason_code"] for value in values) == ["DELIVERY_CONCURRENCY_CEILING","DELIVERY_GUARD_ALLOWED"]
assert all(value["authority"] == "postgresql" and not value["secret_material_included"] for value in values)
PY

# Poison node-local dynamic state. The verifier must still observe only the
# PostgreSQL authority and provider evidence.
sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "UPDATE domains SET reputation_state='QUARANTINED',warming=0 WHERE domain='example.com'; INSERT OR REPLACE INTO warmup_states (tenant_id,domain,state,ceiling_per_hour,policy_ceiling,healthy_windows,updated_at) VALUES ('default','example.com','HEALTHY',999999,999999,99,'poisoned');"
"${kujo_bin}" run "${repo_dir}/tests/cluster_reputation_verify.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/proof-vm.json"
"${kujo_bin}" run "${repo_dir}/tests/cluster_reputation_projection.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/projection-vm.json"
"${kujo_bin}" run "${repo_dir}/tests/cluster_reputation_projection.kujo" --interpreter --allow-fs --allow-env --allow-db >"${fixture_dir}/projection-interpreter.json"
cmp "${fixture_dir}/projection-vm.json" "${fixture_dir}/projection-interpreter.json"

"${repo_dir}/bin/kujo-email" reputation >"${fixture_dir}/status.json"
"${repo_dir}/bin/kujo-email" warmup status >"${fixture_dir}/warmup-status.json"
"${repo_dir}/bin/kujo-email" cluster status --database-url-file "${url_file}" >"${fixture_dir}/cluster-status.json"
python3 - "${repo_dir}" "${fixture_dir}/proof-vm.json" "${fixture_dir}/status.json" "${fixture_dir}/warmup-status.json" "${fixture_dir}/cluster-status.json" <<'PY'
import json,jsonschema,sys
repo=sys.argv[1]
proof,status,warmup,cluster=(json.load(open(path)) for path in sys.argv[2:])
assert proof["ok"] and proof["atomic_concurrency"] == {"allowed":1,"denied":1}
assert proof["google_external"] == proof["microsoft_external"] == "BAD"
assert status["ok"] and status["data"]["authority"] == "postgresql"
assert warmup["ok"] and warmup["data"]["authority"] == "postgresql"
assert cluster["ok"] and cluster["data"]["dynamic_policy_backend"] == "postgresql"
jsonschema.validate(cluster["data"],json.load(open(repo + "/schemas/cluster.schema.json")))
jsonschema.validate(status["data"],json.load(open(repo + "/schemas/cluster-reputation-status.schema.json")))
jsonschema.validate(warmup["data"],json.load(open(repo + "/schemas/cluster-warmup-status.schema.json")))
for value in (proof,status,warmup,cluster):
    text=json.dumps(value)
    assert "poisoned" not in text and "provider@gmail.com" not in text and "recipient-a" not in text
PY

test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_reputation_snapshots')" -ge 5
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_warmup_states')" = 1
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_provider_observations')" = 3
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_guard_decisions')" -ge 6
"${kujo_bin}" run "${repo_dir}/tests/quarantine_snapshot_test.kujo"
"${kujo_bin}" run --interpreter "${repo_dir}/tests/quarantine_snapshot_test.kujo"
echo "postgres cluster reputation and warmup authority: passed"
