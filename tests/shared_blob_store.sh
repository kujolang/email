#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
cleanup() {
  status=$?
  if [[ "${status}" -eq 0 && "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" != "1" ]]; then
    rm -rf "${fixture_dir}"
  else
    printf 'Shared CAS fixture retained: %s\n' "${fixture_dir}" >&2
  fi
}
trap cleanup EXIT
export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_SHARED_BLOB_DIR="${fixture_dir}/shared"
export KUJO_EMAIL_NOW="2026-09-05T00:00:00Z"
python3 "${repo_dir}/tests/blob_directory_publication.py"

relative="$("${repo_dir}/bin/kujo-email" blob-store init --root relative/path)"
rg -q 'EMAIL_BLOB_STORE_ROOT_UNSAFE' <<<"${relative}"
plan="$("${repo_dir}/bin/kujo-email" blob-store init --root "${KUJO_EMAIL_SHARED_BLOB_DIR}")"
plan_hash="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["plan_hash"])' <<<"${plan}")"
wrong="$("${repo_dir}/bin/kujo-email" blob-store init --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --plan-hash em_blob_store_plan_wrong --apply)"
rg -q 'EMAIL_BLOB_STORE_PLAN_HASH_MISMATCH' <<<"${wrong}"
test ! -e "${KUJO_EMAIL_SHARED_BLOB_DIR}"
"${repo_dir}/bin/kujo-email" blob-store init --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --plan-hash "${plan_hash}" --apply >"${fixture_dir}/init.json"
"${repo_dir}/bin/kujo-email" blob-store status --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" >"${fixture_dir}/status.json"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${KUJO_EMAIL_SHARED_BLOB_DIR}")" = "700"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects")" = "700"

source_file="${fixture_dir}/source.bin"
dd if=/dev/zero of="${source_file}" bs=1048576 count=4 status=none
chmod 600 "${source_file}"
source_size="$(python3 "${repo_dir}/tests/file_stat.py" size "${source_file}")"
source_sha="$(shasum -a 256 "${source_file}" | awk '{print $1}')"
wrong_hash="$("${repo_dir}/bin/kujo-email" blob-store put-file --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --tenant tenant-a --source-file "${source_file}" --size "${source_size}" --sha256 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa)"
rg -q 'EMAIL_BLOB_STORE_SOURCE_INTEGRITY_FAILED' <<<"${wrong_hash}"
chmod 644 "${source_file}"
unsafe_source="$("${repo_dir}/bin/kujo-email" blob-store put-file --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --tenant tenant-a --source-file "${source_file}" --size "${source_size}" --sha256 "${source_sha}")"
rg -q 'EMAIL_BLOB_STORE_SOURCE_INTEGRITY_FAILED' <<<"${unsafe_source}"
chmod 600 "${source_file}"
export KUJO_EMAIL_BLOB_TEST_TENANT="tenant-a"
export KUJO_EMAIL_BLOB_TEST_SOURCE="${source_file}"
export KUJO_EMAIL_BLOB_TEST_SIZE="${source_size}"
export KUJO_EMAIL_BLOB_TEST_SHA256="${source_sha}"
pids=()
for index in 1 2 3 4 5 6 7 8; do
  if (( index % 2 == 0 )); then
    "${KUJO_BIN}" run "${repo_dir}/tests/blob_store_put_worker.kujo" --interpreter --allow-fs --allow-env >"${fixture_dir}/put-${index}.json" 2>"${fixture_dir}/put-${index}.stderr" &
  else
    "${KUJO_BIN}" run "${repo_dir}/tests/blob_store_put_worker.kujo" --allow-fs --allow-env >"${fixture_dir}/put-${index}.json" 2>"${fixture_dir}/put-${index}.stderr" &
  fi
  pids+=("$!")
done
worker_failed=0
for pid in "${pids[@]}"; do
  if ! wait "${pid}"; then worker_failed=1; fi
done
test "${worker_failed}" -eq 0
test "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob' | wc -l | tr -d ' ')" = "1"
test -z "$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}" -type f ! -name '*.blob' -print)"
object_path="$(find "${KUJO_EMAIL_SHARED_BLOB_DIR}/objects" -type f -name '*.blob')"
test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${object_path}")" = "600"
test "$(python3 "${repo_dir}/tests/file_stat.py" size "${object_path}")" = "${source_size}"
test "$(shasum -a 256 "${object_path}" | awk '{print $1}')" = "${source_sha}"

for output in "${fixture_dir}"/put-*.json; do
  python3 - "${output}" "${repo_dir}/schemas/blob-store.schema.json" <<'PY'
import json, jsonschema, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], {"worker": sys.argv[1].rsplit("/", 1)[-1], "code": payload.get("code")}
jsonschema.validate(payload, json.load(open(sys.argv[2], encoding="utf-8")))
encoded = json.dumps(payload, sort_keys=True)
assert "internal_path" not in encoded and "source.bin" not in encoded
PY
done

reference="blob:sha256:${source_sha}"
"${repo_dir}/bin/kujo-email" blob-store resolve --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --tenant tenant-a --ref "${reference}" --size "${source_size}" --sha256 "${source_sha}" >"${fixture_dir}/resolve.json"
python3 - "${fixture_dir}/resolve.json" "${repo_dir}/schemas/blob-store.schema.json" <<'PY'
import json, jsonschema, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["command"] == "blob-store.resolve" and payload["ok"]
jsonschema.validate(payload["data"], json.load(open(sys.argv[2], encoding="utf-8")))
assert "internal_path" not in json.dumps(payload)
PY
denied="$("${repo_dir}/bin/kujo-email" blob-store resolve --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --tenant tenant-b --ref "${reference}" --size "${source_size}" --sha256 "${source_sha}")"
rg -q 'EMAIL_BLOB_STORE_NOT_READY' <<<"${denied}"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" send --from sender@example.com --to first@example.net --kind transactional --subject first --text 'shared body' --idempotency-key shared-1 >"${fixture_dir}/send-1.json"
"${repo_dir}/bin/kujo-email" send --from sender@example.com --to second@example.net --kind transactional --subject second --text 'shared body' --idempotency-key shared-2 >"${fixture_dir}/send-2.json"
db_path="${KUJO_EMAIL_STATE_DIR}/email.db"
test "$(sqlite3 "${db_path}" "SELECT COUNT(*) FROM message_blobs WHERE storage_backend='shared-filesystem-cas' AND storage_ref LIKE 'blob:sha256:%';")" = "2"
test "$(sqlite3 "${db_path}" "SELECT COUNT(DISTINCT path) FROM message_blobs WHERE storage_backend='shared-filesystem-cas';")" = "1"
test "$(sqlite3 "${db_path}" "SELECT COUNT(DISTINCT storage_ref) FROM message_blobs WHERE storage_backend='shared-filesystem-cas';")" = "1"
test "$(sqlite3 "${db_path}" 'SELECT COUNT(*) FROM schema_migrations WHERE version=39;')" = "1"
test "$(sqlite3 "${db_path}" "SELECT COUNT(*) FROM pragma_index_list('message_blobs') WHERE [unique]=1;")" = "2"
submission_id="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["message_id"])' "${fixture_dir}/send-1.json")"
mkdir "${fixture_dir}/node-b"
chmod 700 "${fixture_dir}/node-b"
KUJO_EMAIL_BLOB_TEST_DB="${db_path}" KUJO_EMAIL_BLOB_TEST_SUBMISSION="${submission_id}" KUJO_EMAIL_BLOB_TEST_NODE_STATE="${fixture_dir}/node-b" "${KUJO_BIN}" run "${repo_dir}/tests/blob_store_mime_worker.kujo" --allow-fs --allow-env --allow-db >"${fixture_dir}/mime-node-b.json"
rg -q 'shared-blob-mime-evidence.v1' "${fixture_dir}/mime-node-b.json"
rg -q '"blob_count":1' "${fixture_dir}/mime-node-b.json"
test -z "$(rg -o '/[^\" ]+' "${fixture_dir}/mime-node-b.json" || true)"

chmod 600 "${object_path}"
printf 'X' | dd of="${object_path}" bs=1 seek=0 conv=notrunc status=none
tampered="$("${repo_dir}/bin/kujo-email" blob-store resolve --root "${KUJO_EMAIL_SHARED_BLOB_DIR}" --tenant tenant-a --ref "${reference}" --size "${source_size}" --sha256 "${source_sha}")"
rg -q 'EMAIL_BLOB_STORE_OBJECT_INTEGRITY_FAILED' <<<"${tampered}"

unsafe_root="${fixture_dir}/unsafe"
mkdir "${unsafe_root}"
chmod 755 "${unsafe_root}"
unsafe="$("${repo_dir}/bin/kujo-email" blob-store status --root "${unsafe_root}")"
rg -q 'EMAIL_BLOB_STORE_NOT_READY' <<<"${unsafe}"

echo "shared blob store integration: passed"
