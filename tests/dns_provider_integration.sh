#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT
state="${fixture_dir}/state"
current="${fixture_dir}/current.json"
credential="${fixture_dir}/cloudflare.json"
export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"

python3 - "${current}" "${credential}" <<'PY'
import json, pathlib, sys
pathlib.Path(sys.argv[1]).write_text(json.dumps([
    {"id":"unrelated","type":"TXT","name":"example.com","content":"google-site-verification=fixture","ttl":3600}
], sort_keys=True) + "\n")
pathlib.Path(sys.argv[2]).write_text(json.dumps({
    "api_token":"fixture-token-that-must-never-appear",
    "zone_id":"0123456789abcdef0123456789abcdef"
}, sort_keys=True) + "\n")
PY
chmod 0600 "${credential}"
export KUJO_EMAIL_ALLOW_DNS_FIXTURE=1

KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_NOW=2026-09-03T00:00:00Z "${repo_dir}/bin/kujo-email" init example.com >/dev/null
KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_NOW=2026-09-03T00:00:00Z "${repo_dir}/bin/kujo-email" key rotate --domain example.com --selector k1 >/dev/null

KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns plan --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --fixture-apply >"${fixture_dir}/plan-a.json"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns plan --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --fixture-apply >"${fixture_dir}/plan-b.json"
cmp "${fixture_dir}/plan-a.json" "${fixture_dir}/plan-b.json"
python3 - "${fixture_dir}/plan-a.json" "${repo_dir}/schemas/dns-plan.schema.json" <<'PY'
import json, jsonschema, sys
p = json.load(open(sys.argv[1]))
jsonschema.validate(p["data"], json.load(open(sys.argv[2])))
assert p["command"] == "dns.plan" and p["ok"] is True
assert p["data"]["apply_allowed"] is True
assert p["data"]["counts"] == {"blocked":0,"create":6,"delete":0,"manual":1,"unchanged":0,"update":0}
assert p["data"]["changes"][-1]["action"] == "manual"
PY
plan_hash="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["plan_hash"])' "${fixture_dir}/plan-a.json")"

KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --plan-hash "${plan_hash}" >"${fixture_dir}/no-apply.json"
rg -q 'EMAIL_DNS_EXPLICIT_APPLY_REQUIRED' "${fixture_dir}/no-apply.json"

KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --plan-hash em_dns_plan_000000000000000000000000 --apply >"${fixture_dir}/changed.json"
rg -q 'EMAIL_DNS_PLAN_CHANGED' "${fixture_dir}/changed.json"

chmod 0644 "${credential}"
KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --plan-hash "${plan_hash}" --fixture-apply --apply >"${fixture_dir}/unsafe-credential.json"
rg -q 'EMAIL_DNS_CREDENTIAL_FILE_UNSAFE' "${fixture_dir}/unsafe-credential.json"

chmod 0600 "${credential}"
KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 KUJO_EMAIL_NOW=2026-09-03T01:00:00Z "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --plan-hash "${plan_hash}" --fixture-apply --apply >"${fixture_dir}/apply.json"
python3 - "${fixture_dir}/apply.json" "${repo_dir}/schemas/dns-apply.schema.json" <<'PY'
import json, jsonschema, sys
p = json.load(open(sys.argv[1]))
jsonschema.validate(p["data"], json.load(open(sys.argv[2])))
assert p["ok"] is True and p["data"]["applied"] is True
assert p["data"]["fixture"] is True and p["data"]["receipt"]["change_count"] == 6
assert len(p["data"]["receipt"]["request_hashes"]) == 6
PY
test -z "$(rg -F 'fixture-token-that-must-never-appear' "${fixture_dir}/apply.json" "${fixture_dir}/changed.json" "${fixture_dir}/no-apply.json" "${fixture_dir}/plan-a.json" "${fixture_dir}/plan-b.json" "${fixture_dir}/unsafe-credential.json" || true)"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM dns_change_receipts;')" = "1"
test "$(sqlite3 "${state}/email.db" 'SELECT length(credential_fingerprint)=64 FROM dns_change_receipts;')" = "1"

KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --plan-hash "${plan_hash}" --fixture-apply --apply >"${fixture_dir}/replay.json"
rg -q 'EMAIL_DNS_APPLY_IDEMPOTENT_REPLAY' "${fixture_dir}/replay.json"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM dns_change_receipts;')" = "1"

# A fixture receipt cannot certify a live mutation, including idempotent replay.
KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ENABLE_DNS_APPLY=0 "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --plan-hash "${plan_hash}" --apply >"${fixture_dir}/live-replay-denied.json"
rg -q 'EMAIL_DNS_RECEIPT_CONTEXT_UNVERIFIED' "${fixture_dir}/live-replay-denied.json"
python3 - "${credential}" "${fixture_dir}/other-zone.json" <<'PY'
import json, pathlib, sys
p = json.load(open(sys.argv[1])); p['zone_id'] = 'fedcba9876543210fedcba9876543210'
path = pathlib.Path(sys.argv[2]); path.write_text(json.dumps(p)); path.chmod(0o600)
PY
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${fixture_dir}/other-zone.json" --plan-hash "${plan_hash}" --fixture-apply --apply >"${fixture_dir}/zone-replay-denied.json"
rg -q 'EMAIL_DNS_RECEIPT_CONTEXT_UNVERIFIED' "${fixture_dir}/zone-replay-denied.json"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns plan --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${fixture_dir}/other-zone.json" --fixture-apply >"${fixture_dir}/other-zone-plan.json"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns plan --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" >"${fixture_dir}/live-plan.json"
python3 - "${fixture_dir}" <<'PY'
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
plans = [json.loads((p / name).read_text())['data'] for name in ['plan-a.json','other-zone-plan.json','live-plan.json']]
assert len({v['plan_hash'] for v in plans}) == 3
assert plans[0]['execution_profile'] == 'fixture' and plans[2]['execution_profile'] == 'live'
assert plans[0]['target_zone_id'] != plans[1]['target_zone_id']
PY
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM dns_change_receipts;')" = "1"

KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns plan --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --fixture-apply --ipv4 192.0.2.10 >"${fixture_dir}/crash-plan.json"
crash_hash="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["plan_hash"])' "${fixture_dir}/crash-plan.json")"
set +e
KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 KUJO_EMAIL_DNS_FAIL_AFTER_CHANGE=1 "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --ipv4 192.0.2.10 --plan-hash "${crash_hash}" --fixture-apply --apply >"${fixture_dir}/crash.out" 2>&1
crash_code="$?"
set -e
test "${crash_code}" = "4"
rg -q 'EMAIL_DNS_APPLY_FIXTURE_INTERRUPTED' "${fixture_dir}/crash.out"
test "$(sqlite3 "${state}/email.db" "SELECT state||'|'||completed_count FROM dns_change_receipts WHERE plan_hash='${crash_hash}';")" = "APPLYING|1"
KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${current}" --credential-file "${credential}" --ipv4 192.0.2.10 --plan-hash "${crash_hash}" --fixture-apply --apply >"${fixture_dir}/ambiguous.json"
rg -q 'EMAIL_DNS_APPLY_AMBIGUOUS' "${fixture_dir}/ambiguous.json"
rg -q '"completed_count": 1' "${fixture_dir}/ambiguous.json"

python3 - "${fixture_dir}/stale.json" <<'PY'
import json, pathlib, sys
pathlib.Path(sys.argv[1]).write_text(json.dumps([
    {"id":"old-dkim","type":"TXT","name":"old._domainkey.example.com","content":"v=DKIM1; p=OLD","comment":"managed-by=kujo-email"}
], sort_keys=True) + "\n")
PY
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" dns plan --domain example.com --provider cloudflare --current-file "${fixture_dir}/stale.json" --credential-file "${credential}" --fixture-apply --include-deletes >"${fixture_dir}/delete-plan.json"
delete_hash="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["plan_hash"])' "${fixture_dir}/delete-plan.json")"
KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 "${repo_dir}/bin/kujo-email" dns apply --domain example.com --provider cloudflare --current-file "${fixture_dir}/stale.json" --credential-file "${credential}" --include-deletes --plan-hash "${delete_hash}" --fixture-apply --apply >"${fixture_dir}/delete-denied.json"
rg -q 'EMAIL_DNS_DELETE_APPROVAL_REQUIRED' "${fixture_dir}/delete-denied.json"

echo "dns provider integration tests: 38 passed"
