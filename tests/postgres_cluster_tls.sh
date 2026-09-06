#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KUJO="${KUJO:-${ROOT}/../kujo/target/debug/kujo}"
TMP_ROOT="$(mktemp -d)"
DATA_DIR="${TMP_ROOT}/data"
URL_FILE="${TMP_ROOT}/database.url"
PORT="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
SERVER_RUNNING=0

cleanup() {
    if [[ "${SERVER_RUNNING}" == "1" ]]; then pg_ctl -D "${DATA_DIR}" -m immediate stop >/dev/null 2>&1 || true; fi
    rm -rf "${TMP_ROOT}"
}
trap cleanup EXIT

initdb -D "${DATA_DIR}" --no-locale --encoding=UTF8 -A trust >/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=Kujo Email PostgreSQL Test CA' -keyout "${TMP_ROOT}/ca.key" -out "${TMP_ROOT}/ca.pem" >/dev/null 2>&1
openssl req -newkey rsa:2048 -nodes -subj '/CN=localhost' -keyout "${TMP_ROOT}/server.key" -out "${TMP_ROOT}/server.csr" >/dev/null 2>&1
printf 'subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\n' >"${TMP_ROOT}/server.ext"
openssl x509 -req -days 1 -in "${TMP_ROOT}/server.csr" -CA "${TMP_ROOT}/ca.pem" -CAkey "${TMP_ROOT}/ca.key" -CAcreateserial -extfile "${TMP_ROOT}/server.ext" -out "${TMP_ROOT}/server.pem" >/dev/null 2>&1
chmod 600 "${TMP_ROOT}/server.key" "${TMP_ROOT}/ca.pem"
printf 'postgresql://%s:cluster-secret@localhost:%s/postgres?hostaddr=127.0.0.1&connect_timeout=3&sslmode=disable\n' "$(id -un)" "${PORT}" >"${URL_FILE}"
chmod 600 "${URL_FILE}"

if ! pg_ctl -D "${DATA_DIR}" -l "${TMP_ROOT}/postgres.log" -o "-h 127.0.0.1 -k '${TMP_ROOT}' -p ${PORT} -c ssl=on -c ssl_cert_file='${TMP_ROOT}/server.pem' -c ssl_key_file='${TMP_ROOT}/server.key'" -w start >/dev/null; then
    cat "${TMP_ROOT}/postgres.log" >&2
    exit 1
fi
SERVER_RUNNING=1

export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${URL_FILE}"
export KUJO_EMAIL_CLUSTER_TLS_CA_FILE="${TMP_ROOT}/ca.pem"
unset KUJO_EMAIL_ENV KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE || true
for engine in vm interpreter; do
    if [[ "${engine}" == "interpreter" ]]; then
        output="$(${KUJO} run "${ROOT}/tests/postgres_cluster_tls_probe.kujo" --interpreter --allow-db --allow-fs --allow-env 2>&1)"
    else
        output="$(${KUJO} run "${ROOT}/tests/postgres_cluster_tls_probe.kujo" --allow-db --allow-fs --allow-env 2>&1)"
    fi
    python3 -c 'import json,sys; value=json.loads(sys.argv[1].splitlines()[-1]); assert value["ok"] and value["code"] == "EMAIL_CLUSTER_DATABASE_CONNECTED"; assert value["transport_security"] == "verified_tls"; assert value["tls_minimum"] == "TLS1.2"; assert len(value["credential_fingerprint"]) == 64 and len(value["ca_fingerprint"]) == 64; assert not value["secret_material_included"]' "${output}"
    [[ "${output}" != *"cluster-secret"* ]]
    [[ "${output}" != *"BEGIN CERTIFICATE"* ]]
    [[ "${output}" != *"${TMP_ROOT}"* ]]
done

cli_output="$(${KUJO} run "${ROOT}/src/main.kujo" cluster init --database-url-file "${URL_FILE}" --database-ca-file "${TMP_ROOT}/ca.pem" --now-epoch 1000 --allow-db --allow-fs --allow-env 2>&1)"
python3 -c 'import json,sys; value=json.loads(sys.argv[1]); assert value["ok"] and value["command"] == "cluster.init.plan"; assert value["data"]["code"] == "EMAIL_CLUSTER_PLAN_READY"; assert not value["data"]["secret_material_included"]' "${cli_output}"
[[ "${cli_output}" != *"cluster-secret"* ]]
[[ "${cli_output}" != *"BEGIN CERTIFICATE"* ]]
[[ "${cli_output}" != *"${TMP_ROOT}"* ]]

unset KUJO_EMAIL_CLUSTER_TLS_CA_FILE
output="$(${KUJO} run "${ROOT}/tests/postgres_cluster_tls_probe.kujo" --interpreter --allow-db --allow-fs --allow-env 2>&1)"
python3 -c 'import json,sys; value=json.loads(sys.argv[1].splitlines()[-1]); assert not value["ok"] and value["code"] == "EMAIL_CLUSTER_TLS_CA_FILE_UNSAFE"' "${output}"

export KUJO_EMAIL_ENV="test"
export KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE="1"
printf 'postgresql://%s@192.0.2.1:1/postgres?application_name=@localhost/&connect_timeout=1\n' "$(id -un)" >"${URL_FILE}"
chmod 600 "${URL_FILE}"
output="$(${KUJO} run "${ROOT}/tests/postgres_cluster_tls_probe.kujo" --interpreter --allow-db --allow-fs --allow-env 2>&1)"
python3 -c 'import json,sys; value=json.loads(sys.argv[1].splitlines()[-1]); assert not value["ok"] and value["code"] == "EMAIL_CLUSTER_TLS_CA_FILE_UNSAFE"' "${output}"
unset KUJO_EMAIL_ENV KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE
printf 'postgresql://%s:cluster-secret@localhost:%s/postgres?hostaddr=127.0.0.1&connect_timeout=3&sslmode=disable\n' "$(id -un)" "${PORT}" >"${URL_FILE}"
chmod 600 "${URL_FILE}"

export KUJO_EMAIL_CLUSTER_TLS_CA_FILE="${TMP_ROOT}/ca.pem"
chmod 644 "${TMP_ROOT}/ca.pem"
output="$(${KUJO} run "${ROOT}/tests/postgres_cluster_tls_probe.kujo" --interpreter --allow-db --allow-fs --allow-env 2>&1)"
python3 -c 'import json,sys; value=json.loads(sys.argv[1].splitlines()[-1]); assert not value["ok"] and value["code"] == "EMAIL_CLUSTER_TLS_CA_FILE_UNSAFE"' "${output}"
chmod 600 "${TMP_ROOT}/ca.pem"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=Wrong Kujo Email CA' -keyout "${TMP_ROOT}/wrong-ca.key" -out "${TMP_ROOT}/wrong-ca.pem" >/dev/null 2>&1
chmod 600 "${TMP_ROOT}/wrong-ca.pem"
export KUJO_EMAIL_CLUSTER_TLS_CA_FILE="${TMP_ROOT}/wrong-ca.pem"
output="$(${KUJO} run "${ROOT}/tests/postgres_cluster_tls_probe.kujo" --interpreter --allow-db --allow-fs --allow-env 2>&1)"
python3 -c 'import json,sys; value=json.loads(sys.argv[1].splitlines()[-1]); assert not value["ok"] and value["code"] == "EMAIL_CLUSTER_DATABASE_TLS_FAILED"' "${output}"
[[ "${output}" != *"cluster-secret"* ]]

export KUJO_EMAIL_CLUSTER_TLS_CA_FILE="${TMP_ROOT}/ca.pem"
printf 'postgresql://%s:hostname-secret@127.0.0.1:%s/postgres?connect_timeout=3\n' "$(id -un)" "${PORT}" >"${URL_FILE}"
chmod 600 "${URL_FILE}"
output="$(${KUJO} run "${ROOT}/tests/postgres_cluster_tls_probe.kujo" --interpreter --allow-db --allow-fs --allow-env 2>&1)"
python3 -c 'import json,sys; value=json.loads(sys.argv[1].splitlines()[-1]); assert not value["ok"] and value["code"] == "EMAIL_CLUSTER_DATABASE_TLS_FAILED"' "${output}"
[[ "${output}" != *"hostname-secret"* ]]

echo "email PostgreSQL verified TLS: passed"
