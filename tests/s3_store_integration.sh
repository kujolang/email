#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-s3.XXXXXX")"
server_pid=""

cleanup() {
  if [[ -n "${server_pid}" ]]; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

mkdir -m 700 "${fixture_dir}/remote" "${fixture_dir}/cache"
credentials_file="${fixture_dir}/credentials.json"
config_file="${fixture_dir}/config.json"
port_file="${fixture_dir}/port.json"
result_file="${fixture_dir}/result.json"

printf '%s\n' '{"access_key_id":"AKIDEXAMPLE","secret_access_key":"wJalrXUtnFEMI_K7MDENG_bPxRfiCYEXAMPLEKEY","session_token":""}' >"${credentials_file}"
chmod 600 "${credentials_file}"

python3 "${repo_dir}/tests/s3_fixture_server.py" \
  "${fixture_dir}/remote" \
  "${port_file}" \
  >"${fixture_dir}/server.stdout" 2>"${fixture_dir}/server.stderr" &
server_pid=$!

for _ in $(seq 1 100); do
  [[ -s "${port_file}" ]] && break
  kill -0 "${server_pid}" 2>/dev/null || {
    sed -n '1,120p' "${fixture_dir}/server.stderr" >&2
    exit 1
  }
  sleep 0.05
done
[[ -s "${port_file}" ]] || { echo "S3 fixture did not become ready" >&2; exit 1; }
port="$(jq -er '.port | select(type == "number")' "${port_file}")"

jq -n \
  --arg endpoint "http://127.0.0.1:${port}" \
  --arg credentials "${credentials_file}" \
  --arg cache "${fixture_dir}/cache" \
  '{schema:"dev.kujolang.email.s3-store-config.v1",endpoint:$endpoint,region:"us-east-1",bucket:"kujo-email-fixture",prefix:"kujo-email",credential_file:$credentials,cache_directory:$cache,destination_policy:"default",timeout_ms:5000,fixture_http:true}' \
  >"${config_file}"
chmod 600 "${config_file}"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1])),json.load(open(sys.argv[2])))' "${config_file}" "${repo_dir}/schemas/s3-store-config.schema.json"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1])),json.load(open(sys.argv[2])))' "${credentials_file}" "${repo_dir}/schemas/s3-store-credentials.schema.json"

status_file="${fixture_dir}/status.json"
plan_file="${fixture_dir}/plan.json"
for command in status init; do
  output_file="${status_file}"
  [[ "${command}" == "init" ]] && output_file="${plan_file}"
  KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_S3_FIXTURE=1 KUJO_EMAIL_S3_NOW_EPOCH=1700000000 \
  KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 KUJO_BIN="${kujo_bin}" \
    "${repo_dir}/bin/kujo-email" blob-store "${command}" --root "s3-config:${config_file}" >"${output_file}"
  python3 -c 'import json,jsonschema,sys; value=json.load(open(sys.argv[1])); assert value["ok"]; jsonschema.validate(value["data"],json.load(open(sys.argv[2])))' "${output_file}" "${repo_dir}/schemas/blob-store.schema.json"
done
jq -e '.command == "blob-store.status" and .data.backend == "s3-compatible" and .data.remote_verified' "${status_file}" >/dev/null
jq -e '.command == "blob-store.init.plan" and .data.plan.backend == "s3-compatible" and (.data.plan.mutation_required | not)' "${plan_file}" >/dev/null

chmod 0644 "${config_file}"
unsafe_mode="$(KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_S3_FIXTURE=1 KUJO_EMAIL_S3_NOW_EPOCH=1700000000 KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 KUJO_BIN="${kujo_bin}" "${repo_dir}/bin/kujo-email" blob-store status --root "s3-config:${config_file}")"
jq -e '.ok == false and .data.code == "EMAIL_S3_CONFIG_FILE_UNSAFE" and .data.secret_material_included == false' <<<"${unsafe_mode}" >/dev/null
chmod 0600 "${config_file}"

chmod 0644 "${credentials_file}"
unsafe_credential_mode="$(KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_S3_FIXTURE=1 KUJO_EMAIL_S3_NOW_EPOCH=1700000000 KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 KUJO_BIN="${kujo_bin}" "${repo_dir}/bin/kujo-email" blob-store status --root "s3-config:${config_file}")"
jq -e '.ok == false and .data.code == "EMAIL_S3_CREDENTIAL_FILE_UNSAFE" and .data.secret_material_included == false' <<<"${unsafe_credential_mode}" >/dev/null
chmod 0600 "${credentials_file}"

credential_link="${fixture_dir}/credentials-link.json"
ln -s "${credentials_file}" "${credential_link}"
credential_link_config="${fixture_dir}/credential-link-config.json"
jq --arg credential_link "${credential_link}" '.credential_file=$credential_link' "${config_file}" >"${credential_link_config}"
chmod 0600 "${credential_link_config}"
unsafe_credential_link="$(KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_S3_FIXTURE=1 KUJO_EMAIL_S3_NOW_EPOCH=1700000000 KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 KUJO_BIN="${kujo_bin}" "${repo_dir}/bin/kujo-email" blob-store status --root "s3-config:${credential_link_config}")"
jq -e '.ok == false and .data.code == "EMAIL_S3_CREDENTIAL_FILE_UNSAFE" and .data.secret_material_included == false' <<<"${unsafe_credential_link}" >/dev/null

unsafe_policy_config="${fixture_dir}/unsafe-policy.json"
jq '.endpoint="https://127.0.0.1:443" | .fixture_http=false | .destination_policy="default"' "${config_file}" >"${unsafe_policy_config}"
chmod 0600 "${unsafe_policy_config}"
unsafe_policy="$(KUJO_BIN="${kujo_bin}" "${repo_dir}/bin/kujo-email" blob-store status --root "s3-config:${unsafe_policy_config}")"
jq -e '.ok == false and .data.code == "EMAIL_S3_DESTINATION_POLICY_UNSAFE" and .data.secret_material_included == false' <<<"${unsafe_policy}" >/dev/null

private_production_config="${fixture_dir}/private-production.json"
jq '.endpoint="https://127.0.0.1:443" | .fixture_http=false | .destination_policy="deny_private"' "${config_file}" >"${private_production_config}"
chmod 0600 "${private_production_config}"
private_production="$(KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 KUJO_EMAIL_S3_NOW_EPOCH=1700000000 KUJO_BIN="${kujo_bin}" "${repo_dir}/bin/kujo-email" blob-store status --root "s3-config:${private_production_config}")"
jq -e '.ok == false and .data.code == "EMAIL_S3_REMOTE_NOT_READY" and .data.reason_code == "EMAIL_S3_LIST_TRANSPORT_FAILED" and .data.secret_material_included == false' <<<"${private_production}" >/dev/null

if ! KUJO_EMAIL_ENV=test \
KUJO_EMAIL_ALLOW_S3_FIXTURE=1 \
KUJO_EMAIL_S3_NOW_EPOCH=1700000000 \
KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 \
KUJO_EMAIL_S3_ROOT="s3-config:${config_file}" \
  "${kujo_bin}" run "${repo_dir}/tests/s3_store_fixture.kujo" \
    --untrusted --allow-env-read --allow-fs-read --allow-fs-write --allow-fs-delete --allow-net-client --allow-clock \
    >"${result_file}"; then
  sed -n '1,120p' "${result_file}" >&2
  sed -n '1,160p' "${fixture_dir}/server.stderr" >&2
  exit 1
fi

jq -e '.' "${result_file}" >/dev/null
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1])),json.load(open(sys.argv[2])))' "${result_file}" "${repo_dir}/schemas/s3-store-fixture.schema.json"

if rg -F -q -- "wJalrXUtnFEMI_K7MDENG_bPxRfiCYEXAMPLEKEY" "${result_file}" || \
   rg -F -q -- "AKIDEXAMPLE" "${result_file}" || \
   rg -F -q -- "${fixture_dir}" "${result_file}" || \
   rg -F -q -- "127.0.0.1:${port}" "${result_file}" || \
   rg -F -q -- "Kujo Email S3-compatible object evidence" "${result_file}" || \
   rg -F -q -- "${fixture_dir}" "${status_file}" "${plan_file}" || \
   rg -F -q -- "AKIDEXAMPLE" "${status_file}" "${plan_file}" || \
   rg -F -q -- "${fixture_dir}" <<<"${unsafe_mode}${unsafe_credential_mode}${unsafe_credential_link}${unsafe_policy}${private_production}" || \
   rg -F -q -- "AKIDEXAMPLE" <<<"${unsafe_mode}${unsafe_credential_mode}${unsafe_credential_link}${unsafe_policy}${private_production}"; then
  echo "S3 public receipt leaked private material" >&2
  exit 1
fi

tamper_source="${fixture_dir}/tamper-source.bin"
python3 -c 'import pathlib,sys; pathlib.Path(sys.argv[1]).write_bytes(b"A" * 32)' "${tamper_source}"
chmod 0600 "${tamper_source}"
tamper_digest="$(shasum -a 256 "${tamper_source}" | awk '{print $1}')"
tamper_put_file="${fixture_dir}/tamper-put.json"
KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_S3_FIXTURE=1 KUJO_EMAIL_S3_NOW_EPOCH=1700000000 \
KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 KUJO_BIN="${kujo_bin}" \
  "${repo_dir}/bin/kujo-email" blob-store put-file --root "s3-config:${config_file}" \
    --tenant tenant-tamper --source-file "${tamper_source}" --size 32 --sha256 "${tamper_digest}" \
    >"${tamper_put_file}"
jq -e --arg digest "${tamper_digest}" '.ok and .data.sha256 == $digest and .data.size == 32' "${tamper_put_file}" >/dev/null
tamper_tenant_hash="$(printf '%s' tenant-tamper | shasum -a 256 | awk '{print $1}')"
tamper_remote="${fixture_dir}/remote/kujo-email/objects/${tamper_tenant_hash}/${tamper_digest}.blob"
tamper_cache="${fixture_dir}/cache/objects/${tamper_tenant_hash}/${tamper_digest}.blob"
python3 -c 'import pathlib,sys; pathlib.Path(sys.argv[1]).write_bytes(b"B" * 32)' "${tamper_remote}"
chmod 0600 "${tamper_remote}"
rm -f "${tamper_cache}"
tamper_resolve_file="${fixture_dir}/tamper-resolve.json"
KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_S3_FIXTURE=1 KUJO_EMAIL_S3_NOW_EPOCH=1700000000 \
KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 KUJO_BIN="${kujo_bin}" \
  "${repo_dir}/bin/kujo-email" blob-store resolve --root "s3-config:${config_file}" \
    --tenant tenant-tamper --ref "blob:sha256:${tamper_digest}" --size 32 --sha256 "${tamper_digest}" \
    >"${tamper_resolve_file}"
jq -e '.ok == false and .data.code == "EMAIL_S3_OBJECT_INTEGRITY_FAILED" and .data.secret_material_included == false' "${tamper_resolve_file}" >/dev/null
[[ ! -e "${tamper_cache}" ]] || { echo "S3 integrity failure left a poisoned cache object" >&2; exit 1; }
if rg -F -q -- "${fixture_dir}" "${tamper_put_file}" "${tamper_resolve_file}" || \
   rg -F -q -- "AKIDEXAMPLE" "${tamper_put_file}" "${tamper_resolve_file}"; then
  echo "S3 tamper receipt leaked private material" >&2
  exit 1
fi

python3 - "${fixture_dir}/remote" <<'PY'
import hashlib,os,pathlib,sys
tenant_hash=hashlib.sha256(b"tenant-page").hexdigest()
root=pathlib.Path(sys.argv[1]) / "kujo-email" / "objects" / tenant_hash
root.mkdir(parents=True,exist_ok=True,mode=0o700)
for index in range(1001):
    content=f"pagination-{index}".encode()
    path=root / (hashlib.sha256(content).hexdigest() + ".blob")
    path.write_bytes(content)
    os.chmod(path,0o600)
PY

inventory_file="${fixture_dir}/inventory.json"
KUJO_EMAIL_ENV=test \
KUJO_EMAIL_ALLOW_S3_FIXTURE=1 \
KUJO_EMAIL_S3_NOW_EPOCH=1700000000 \
KUJO_ALLOW_PRIVATE_NETWORK_DESTINATIONS=1 \
KUJO_EMAIL_S3_ROOT="s3-config:${config_file}" \
  "${kujo_bin}" run "${repo_dir}/tests/s3_inventory_fixture.kujo" \
    --untrusted --allow-env-read --allow-fs-read --allow-fs-write --allow-net-client --allow-clock \
    >"${inventory_file}"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1])),json.load(open(sys.argv[2])))' "${inventory_file}" "${repo_dir}/schemas/s3-inventory-fixture.schema.json"
if rg -F -q -- "AKIDEXAMPLE" "${inventory_file}" || rg -F -q -- "${fixture_dir}" "${inventory_file}" || rg -F -q -- "127.0.0.1:${port}" "${inventory_file}"; then
  echo "S3 inventory receipt leaked private material" >&2
  exit 1
fi

echo "s3-compatible object store integration: passed"
