#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO:-${repo_dir}/../kujo/target/debug/kujo}"
db_name="kujo_email_cluster_smtp_${$}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-cluster-smtp.XXXXXX")"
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

for command in createdb dropdb psql openssl python3; do command -v "${command}" >/dev/null; done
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
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1
export KUJO_EMAIL_NOW=2026-09-05T00:00:00Z
export KUJO_EMAIL_NOW_EPOCH=1700000100

"${kujo_bin}" run "${repo_dir}/tests/cluster_http_setup.kujo" --allow-fs --allow-env --allow-db >/dev/null
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/base-state"
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST \
  "${repo_dir}/bin/kujo-email" init example.com >/dev/null
env -u KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE -u KUJO_EMAIL_CLUSTER_CONFIG_VERSION -u KUJO_EMAIL_CLUSTER_CONFIG_DIGEST \
  "${repo_dir}/bin/kujo-email" credential create --name cluster-smtp --scopes email:send:transactional \
  --secret-output-file "${fixture_dir}/smtp.secret" --apply >/dev/null
smtp_secret="$(<"${fixture_dir}/smtp.secret")"
smtp_id="${smtp_secret%%.*}"
control_plan="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000001)"
control_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${control_plan}")"
control_receipt="$("${repo_dir}/bin/kujo-email" cluster control publish --database-url-file "${url_file}" --version 1 --now-epoch 1700000001 --plan-hash "${control_hash}" --apply)"
export KUJO_EMAIL_CLUSTER_CONFIG_DIGEST="$(python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["ok"]; print(v["data"]["digest"])' <<<"${control_receipt}")"
export KUJO_EMAIL_CLUSTER_CONTROL_AUTHORITY=1
cp -R "${fixture_dir}/base-state" "${fixture_dir}/node-a"
cp -R "${fixture_dir}/base-state" "${fixture_dir}/node-b"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' \
  -addext 'subjectAltName=DNS:localhost' -keyout "${fixture_dir}/key.pem" \
  -out "${fixture_dir}/cert.pem" >"${fixture_dir}/openssl.log" 2>&1
chmod 0600 "${fixture_dir}/key.pem"

ports="$(python3 - <<'PY'
import socket
values=[]
for _ in range(2):
    sock=socket.socket(); sock.bind(("127.0.0.1",0)); values.append(sock.getsockname()[1]); sock.close()
print(*values)
PY
)"
read -r port_a port_b <<<"${ports}"

submit() {
  local node="$1" port="$2"
  KUJO_EMAIL_STATE_DIR="${fixture_dir}/node-${node}" "${repo_dir}/bin/kujo-email" server smtp-submission \
    --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 1 \
    --certificate-path "${fixture_dir}/cert.pem" --private-key-path "${fixture_dir}/key.pem" \
    --read-timeout-ms 5000 --write-timeout-ms 5000 >"${fixture_dir}/node-${node}.json" 2>"${fixture_dir}/node-${node}.err" &
  server_pid="$!"
  python3 - "${port}" "${fixture_dir}/cert.pem" "${smtp_id}" "${smtp_secret}" <<'PY'
import smtplib,ssl,sys,time
port=int(sys.argv[1]); context=ssl.create_default_context(cafile=sys.argv[2])
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    try:
        client=smtplib.SMTP("localhost",port,timeout=5); break
    except OSError: time.sleep(0.05)
else: raise AssertionError("cluster SMTP node did not start")
client.ehlo(); client.starttls(context=context); client.ehlo(); client.login(sys.argv[3],sys.argv[4])
message=("Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
         "From: billing@example.com\r\nTo: recipient@gmail.com\r\n"
         "Subject: Cluster SMTP receipt\r\nMIME-Version: 1.0\r\n"
         "Content-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: 7bit\r\n\r\n"
         "same-private-smtp-body\r\n")
assert client.sendmail("billing@example.com",["recipient@gmail.com"],message)=={}
client.quit()
PY
  wait "${server_pid}"
  server_pid=""
  rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/node-${node}.json"
}

submit a "${port_a}"
submit b "${port_b}"

test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_submissions')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_recipients')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_queue')" = "1"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_events')" = "2"
test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_limit_decisions')" = "1"
test "$(psql -d "${db_name}" -Atc "SELECT COUNT(*) FROM email_cluster_limit_buckets WHERE subject_key='${smtp_id}' AND accepted_recipients=1")" = "2"
test "$(sqlite3 "${fixture_dir}/node-a/email.db" 'SELECT COUNT(*) FROM messages')" = "0"
test "$(sqlite3 "${fixture_dir}/node-b/email.db" 'SELECT COUNT(*) FROM messages')" = "0"
test "$(find "${fixture_dir}/node-a/smtp-spool" "${fixture_dir}/node-b/smtp-spool" -type f | wc -l | tr -d ' ')" = "0"

payload_ref="$(psql -d "${db_name}" -Atc 'SELECT payload_ref FROM email_cluster_submissions')"
payload_sha="${payload_ref#blob:sha256:}"
manifest_path="$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}" -type f -name "${payload_sha}.blob")"
python3 - "${repo_dir}" "${manifest_path}" <<'PY'
import json,jsonschema,sys
value=json.load(open(sys.argv[2])); jsonschema.validate(value,json.load(open(sys.argv[1]+"/schemas/cluster-message-manifest.schema.json")))
assert value["metadata"]=={"submission_transport":"smtp"}
assert value["credential_id"] and len(value["parts"])==1 and len(value["recipients"])==1
assert "same-private-smtp-body" not in open(sys.argv[2]).read()
PY
if rg -F "${smtp_secret}" "${KUJO_EMAIL_SHARED_BLOB_DIR}" "${fixture_dir}"/node-*.json "${fixture_dir}"/node-*.err >/dev/null; then exit 1; fi

echo "postgres cluster SMTP submission: passed"
