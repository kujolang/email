#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_projection_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-projection.XXXXXX")"
url_file="${fixture_dir}/database.url"
cleanup() {
  dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

for command in createdb dropdb psql sqlite3 python3; do command -v "${command}" >/dev/null; done
createdb "${db_name}"
umask 077
printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" >"${url_file}"
chmod 0600 "${url_file}"
export KUJO_BIN="${kujo_bin}"
export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${url_file}"
export KUJO_EMAIL_CLUSTER_CONFIG_VERSION=1
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/shared-cas"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_ENV=test
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=100

"${kujo_bin}" run "${repo_dir}/tests/cluster_http_setup.kujo" --allow-fs --allow-env --allow-db >/dev/null
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST \
  "${repo_dir}/bin/kujo-email" init example.com >/dev/null
sent="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to victim@gmail.com \
  --kind transactional --subject Projection --text private-body --idempotency-key projection-conflict)"
message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${sent}")"
sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" \
  "INSERT INTO messages (id,tenant_id,idempotency_key,kind,sender,recipient,subject,state,provider,created_at) VALUES ('${message_id}','default','poison','transactional','attacker@example.com','attacker@example.net','poison','QUEUED','other','2026-09-05T00:00:00Z')"

leased="$("${repo_dir}/bin/kujo-email" queue lease --worker projection-worker --now-epoch 100 --lease-seconds 30)"
python3 -c 'import json,sys; value=json.load(sys.stdin); assert value["ok"] and value["data"]["leased"] is False and value["data"]["code"] == "EMAIL_CLUSTER_LOCAL_PROJECTION_CONFLICT"; assert "private-body" not in json.dumps(value)' <<<"${leased}"
test "$(psql -d "${db_name}" -Atc "SELECT state || ':' || execution_started::text || ':' || reason_code FROM email_cluster_queue WHERE message_id='${message_id}'")" = "DEFERRED:false:EMAIL_CLUSTER_LOCAL_PROJECTION_CONFLICT"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_executions WHERE message_id='${message_id}'")" = "0"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_attempts WHERE message_id='${message_id}'")" = "0"

echo "postgres cluster projection conflict: passed"
