#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

fake_kujo="${fixture_dir}/kujo"
args_file="${fixture_dir}/args"
cat >"${fake_kujo}" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" >"${KUJO_EMAIL_LAUNCHER_ARGS_FILE}"
SH
chmod 700 "${fake_kujo}"

run_launcher() {
  : >"${args_file}"
  KUJO_BIN="${fake_kujo}" KUJO_EMAIL_LAUNCHER_ARGS_FILE="${args_file}" \
    "${repo_dir}/bin/kujo-email" "$@"
}

run_launcher status
if grep -Fxq -- '--scheduler-no-timeout' "${args_file}"; then
  printf 'ordinary commands must retain the bounded scheduler deadline\n' >&2
  exit 1
fi

for service in start https-service scheduler-service webhook-service smtp-inbound-service smtp-submission-service; do
  run_launcher server "${service}"
  test "$(grep -Fxc -- '--scheduler-no-timeout' "${args_file}")" = "1"
  test "$(sed -n '1p' "${args_file}")" = "run"
  test "$(sed -n '3p' "${args_file}")" = "--scheduler-no-timeout"
  test "$(sed -n '4p' "${args_file}")" = "--"
done

for fixture_service in smtp-inbound smtp-submission spool-recover control; do
  run_launcher server "${fixture_service}"
  if grep -Fxq -- '--scheduler-no-timeout' "${args_file}"; then
    printf 'finite server command %s must retain the bounded scheduler deadline\n' "${fixture_service}" >&2
    exit 1
  fi
done

printf 'launcher scheduler contract passed\n'
