#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO_BIN:-${KUJO:-${repo_dir}/../kujo/target/release/kujo}}"
fixture="$(mktemp -d "${TMPDIR:-/tmp}/email-release-pg.XXXXXX")"
db_name="email_release_${$}"
cleanup() { dropdb --if-exists "${db_name}" >/dev/null 2>&1 || true; rm -rf "${fixture}"; }
trap cleanup EXIT
umask 077
for mode in vm interpreter; do
  createdb "${db_name}"
  printf 'postgresql://%s@localhost/%s\n' "$(id -un)" "${db_name}" > "${fixture}/url"
  runtime_args=(run)
  if [[ "$mode" == interpreter ]]; then runtime_args+=(--interpreter); fi
  KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1 KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${fixture}/url" \
    "$kujo_bin" "${runtime_args[@]}" "${repo_dir}/tests/reputation_release_postgres.kujo"
  dropdb "${db_name}"
  createdb "${db_name}"
  export KUJO_EMAIL_ENV=test KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1
  export KUJO_EMAIL_CLUSTER_DATABASE_URL_FILE="${fixture}/url" KUJO_EMAIL_RELEASE_TEST_REQUEST="${fixture}/request.json"
  KUJO_EMAIL_RELEASE_TEST_MODE=plan "$kujo_bin" "${runtime_args[@]}" "${repo_dir}/tests/reputation_release_postgres.kujo"
  KUJO_EMAIL_RELEASE_TEST_MODE=apply "$kujo_bin" "${runtime_args[@]}" "${repo_dir}/tests/reputation_release_postgres.kujo" > "${fixture}/race-a.json" &
  race_a=$!
  KUJO_EMAIL_RELEASE_TEST_MODE=apply "$kujo_bin" "${runtime_args[@]}" "${repo_dir}/tests/reputation_release_postgres.kujo" > "${fixture}/race-b.json" &
  race_b=$!
  wait "$race_a"
  wait "$race_b"
  jq -s -e 'all(.[]; .ok) and ([.[] | select(.mutation_applied)] | length)==1 and ([.[] | select(.idempotent_replay)] | length)==1' "${fixture}/race-a.json" "${fixture}/race-b.json" >/dev/null
  test "$(psql -d "${db_name}" -Atc 'SELECT COUNT(*) FROM email_cluster_reputation_releases')" = 1
  dropdb "${db_name}"
  echo "PostgreSQL release concurrent replay: ${mode} passed"
  createdb "${db_name}"
  KUJO_EMAIL_RELEASE_TEST_MODE=plan "$kujo_bin" "${runtime_args[@]}" "${repo_dir}/tests/reputation_release_postgres.kujo"
  python3 "${repo_dir}/tests/reputation_release_crash.py" "$kujo_bin" "$db_name" "$mode"
  dropdb "${db_name}"
done
