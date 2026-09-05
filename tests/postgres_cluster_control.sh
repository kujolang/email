#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_control_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-control.XXXXXX")"
url_file="${fixture_dir}/database.url"
cleanup() {
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  if [[ "${KEEP_FIXTURE:-0}" == 1 ]]; then printf 'fixture retained: %s\n' "${fixture_dir}" >&2; return; fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT
trap 'printf "postgres cluster control failed at line %s\n" "${LINENO}" >&2' ERR

for command in createdb dropdb psql python3 sqlite3; do command -v "${command}" >/dev/null; done
test -x "${kujo_bin}"
createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_ENV=test
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=1700000100

"${kujo_bin}" run "${repo_dir}/tests/cluster_init_fixture.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/init.json"
python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["current_version"] == 7' "${fixture_dir}/init.json"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" credential create --name canonical-api --scopes email:send:transactional,email:message:read-own \
  --secret-output-file "${fixture_dir}/credential.secret" --apply >"${fixture_dir}/credential.json"
credential_secret="$(<"${fixture_dir}/credential.secret")"
credential_id="${credential_secret%%.*}"
dkim="$("${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector control1)"
record="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["dns"]["value"])' <<<"${dkim}")"
KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" key verify --domain example.com --selector control1 --fixture-record "${record}" >/dev/null
"${repo_dir}/bin/kujo-email" key activate --domain example.com --selector control1 >/dev/null
"${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector control2 >/dev/null
"${repo_dir}/bin/kujo-email" ip-pool create --name canonical --ip 127.0.0.1 --domain example.com \
  --kind transactional --criticality normal --priority 1 --apply >/dev/null

publish_control() {
  local version="$1" epoch="$2" prefix="$3"
  local plan hash
  plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version "${version}" --now-epoch "${epoch}")"
  printf '%s\n' "${plan}" >"${fixture_dir}/${prefix}-plan.json"
  hash="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"] and v["command"] == "cluster.control.publish.plan"; print(v["data"]["plan_hash"])' <<<"${plan}")"
  "${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version "${version}" --now-epoch "${epoch}" \
    --plan-hash "${hash}" --apply >"${fixture_dir}/${prefix}-receipt.json"
}

publish_control 1 1700000101 v1
digest_v1="$(python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["data"]["mutation_applied"] and not v["data"]["secret_material_included"]; print(v["data"]["digest"])' "${fixture_dir}/v1-receipt.json")"
v1_hash="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["plan_hash"])' "${fixture_dir}/v1-plan.json")"
"${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000101 \
  --plan-hash "${v1_hash}" --apply >"${fixture_dir}/v1-replay.json"
python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["data"]["idempotent_replay"] and v["data"]["mutation_applied"]' "${fixture_dir}/v1-replay.json"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_control_snapshots')" = 1
test "$(psql -d "${db_name}" -Atc "SELECT digest FROM email_cluster_configs WHERE state='ACTIVE'")" = "${digest_v1}"
psql -d "${db_name}" -Atc 'SELECT document_json FROM email_cluster_control_snapshots WHERE version=1' >"${fixture_dir}/snapshot-v1.json"
python3 - "${repo_dir}" "${fixture_dir}/snapshot-v1.json" "${digest_v1}" <<'PY'
import hashlib,json,jsonschema,sys
raw=open(sys.argv[2],"rb").read().rstrip(b"\n")
value=json.loads(raw)
jsonschema.validate(value,json.load(open(sys.argv[1] + "/schemas/cluster-control-snapshot.schema.json")))
assert hashlib.sha256(raw).hexdigest() == sys.argv[3]
assert value["version"] == 1 and len(value["domains"]) == 1 and len(value["credentials"]) == 1
assert len(value["dkim_keys"]) == 2 and len(value["ip_pools"]) == 1
assert "private_key" not in json.dumps(value) and "credential.secret" not in json.dumps(value)
PY

export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=1
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="${digest_v1}"
export KUJO_EMAIL_CONTROL_CREDENTIAL_ID="${credential_id}"
export KUJO_EMAIL_CONTROL_SECRET_FILE="${fixture_dir}/credential.secret"
"${kujo_bin}" run "${repo_dir}/tests/cluster_control_runtime_test.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/runtime-ready.json"
python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["mode"] == "ready" and v["wrong_key_code"] == "EMAIL_DKIM_PRIVATE_KEY_IDENTITY_MISMATCH" and not v["secret_material_included"]' "${fixture_dir}/runtime-ready.json"
"${kujo_bin}" run "${repo_dir}/tests/cluster_control_runtime_test.kujo" --interpreter --allow-fs --allow-env --allow-db >"${fixture_dir}/runtime-ready-interpreter.json"
cmp "${fixture_dir}/runtime-ready.json" "${fixture_dir}/runtime-ready-interpreter.json"

sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "UPDATE domains SET host='drift.example.com' WHERE domain='example.com'"
KUJO_EMAIL_CONTROL_EXPECT=drift "${kujo_bin}" run "${repo_dir}/tests/cluster_control_runtime_test.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/runtime-drift.json"

conflict_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000102)"
conflict_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${conflict_plan}")"
"${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000102 \
  --plan-hash "${conflict_hash}" --apply >"${fixture_dir}/conflict.json"
python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert not v["ok"] and v["data"]["code"] == "EMAIL_CLUSTER_CONTROL_VERSION_CONFLICT" and not v["data"]["mutation_applied"]' "${fixture_dir}/conflict.json"
sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "UPDATE domains SET host='mail.example.com' WHERE domain='example.com'"

env -u KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST \
  KUJO_EMAIL_ENV=production KUJO_EMAIL_CONTROL_EXPECT=identity \
  "${kujo_bin}" run "${repo_dir}/tests/cluster_control_runtime_test.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/runtime-production-required.json"

"${repo_dir}/bin/kujo-email" credential revoke --id "${credential_id}" --audit-reason 'cluster control rotation' --apply >/dev/null
publish_control 2 1700000103 v2
digest_v2="$(python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["data"]["mutation_applied"]; print(v["data"]["digest"])' "${fixture_dir}/v2-receipt.json")"
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=2
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="${digest_v2}"
KUJO_EMAIL_CONTROL_EXPECT=revoked "${kujo_bin}" run "${repo_dir}/tests/cluster_control_runtime_test.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/runtime-revoked.json"

"${repo_dir}/bin/kujo-email" cluster status --database-url-file "${url_file}" >"${fixture_dir}/status.json"
python3 - "${repo_dir}" "${fixture_dir}/status.json" "${credential_secret}" <<'PY'
import json,jsonschema,sys
value=json.load(open(sys.argv[2]))
jsonschema.validate(value["data"],json.load(open(sys.argv[1] + "/schemas/cluster.schema.json")))
assert value["ok"] and value["data"]["control_plane_ready"]
assert value["data"]["control_plane_backend"] == "postgresql-immutable-snapshot"
assert len(value["data"]["control_snapshots"]) == 2
assert sys.argv[3] not in json.dumps(value) and "secret_hash" not in json.dumps(value)
PY

echo "postgres cluster canonical control authority: passed"
