#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
cleanup() { rm -rf "${fixture_dir}"; }
trap cleanup EXIT
export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"

# A permissive caller umask must not expose a new database. An existing
# dedicated, owner-writable state directory is tightened before opening it.
legacy_mode_dir="${fixture_dir}/legacy-mode"
mkdir -m 755 "${legacy_mode_dir}"
(
  umask 022
  KUJO_EMAIL_STATE_DIR="${legacy_mode_dir}" "${repo_dir}/bin/kujo-email" init example.com >/dev/null
)
python3 - "${legacy_mode_dir}" <<'PYTHON'
from pathlib import Path
import stat
import sys

root = Path(sys.argv[1])
assert stat.S_IMODE(root.stat().st_mode) == 0o700
assert stat.S_IMODE((root / "email.db").stat().st_mode) == 0o600
PYTHON

mkdir -m 0777 "${fixture_dir}/shared-state"
if KUJO_EMAIL_STATE_DIR="${fixture_dir}/shared-state" "${repo_dir}/bin/kujo-email" init example.com >"${fixture_dir}/shared-state.log" 2>&1; then
  echo "Shared writable state was accepted" >&2
  exit 1
fi
rg -q 'EMAIL_STATE_DIRECTORY_UNSAFE' "${fixture_dir}/shared-state.log"
test ! -e "${fixture_dir}/shared-state/email.db"

# Concurrent opens create and retire the same WAL and SHM sidecars. Every
# caller must finish independently, without retrying a failed CLI command.
for round in 1 2 3; do
  callers=()
  for client in 1 2 3 4; do
    KUJO_EMAIL_STATE_DIR="${legacy_mode_dir}" "${repo_dir}/bin/kujo-email" queue status >/dev/null &
    callers+=("$!")
  done
  for caller in "${callers[@]}"; do wait "${caller}"; done
done

for sidecar in email.db-wal email.db-shm email.db-journal; do
  unsafe="${fixture_dir}/unsafe-${sidecar}"
  mkdir -m 700 "${unsafe}"
  case "${sidecar}" in
    email.db-wal) ln -s "${legacy_mode_dir}/email.db" "${unsafe}/${sidecar}" ;;
    email.db-shm) ln -s "${fixture_dir}/absent" "${unsafe}/${sidecar}" ;;
    email.db-journal) mkdir "${unsafe}/${sidecar}" ;;
  esac
  if KUJO_EMAIL_STATE_DIR="${unsafe}" "${repo_dir}/bin/kujo-email" queue status >"${fixture_dir}/unsafe.log" 2>&1; then
    echo "Unsafe SQLite sidecar was accepted: ${sidecar}" >&2
    exit 1
  fi
  rg -q 'EMAIL_STATE_DATABASE_PATH_UNSAFE' "${fixture_dir}/unsafe.log"
  test ! -e "${unsafe}/email.db"
done

new_state() {
  local name="$1"
  local state="${fixture_dir}/${name}"
  KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" init example.com >/dev/null
  printf '%s' "${state}"
}

assert_history() {
  python3 - "$1/email.db" <<'PY'
import sqlite3
import sys

expected = [
    "durable-queue-attempts", "dkim-key-lifecycle", "scoped-api-credentials",
    "one-click-unsubscribe", "bounded-inbound-smtp-fixture",
    "reputation-and-warmup-snapshots", "ip-pools-and-policy-assignment",
    "message-ip-pool-selection", "normalized-feedback-ingestion",
    "authenticated-smtp-submission", "normalized-tls-reports",
    "audited-suppression-removal", "signed-webhook-delivery",
    "authenticated-relay-config", "durable-delivery-executions",
    "ip-pool-source-verification", "fail-closed-open-relay-readiness",
    "dmarc-aggregate-reports", "destination-reputation-signal-ledger",
    "bounded-compressed-dmarc-reports", "signed-external-open-relay-readiness",
    "bounded-concurrent-smtp-services", "streamed-smtp-spool-recovery",
    "inbound-spf-observations", "inbound-dkim-observations",
    "rfc9989-inbound-dmarc-enforcement", "rfc9990-rfc9991-report-interoperability",
    "submission-idempotency-payload-binding", "retained-message-artifact-lifecycle",
    "bounded-streaming-http-blob-uploads", "bounded-concurrent-public-https-service",
    "supervised-webhook-dispatcher", "ordered-restartable-migration-runner",
    "deterministic-dns-plan-apply-receipts", "managed-signing-key-lifecycle",
    "rfc5322-case-preserving-addresses", "provider-feedback-origin-policies",
    "deterministic-abuse-send-limits", "shared-content-addressed-message-blobs", "indexed-queue-and-tenant-events", "authorized-reputation-release",
]
rows = sqlite3.connect(sys.argv[1]).execute(
    "SELECT version,name FROM schema_migrations ORDER BY version"
).fetchall()
assert rows == list(enumerate(expected, 1)), rows
PY
}

state="$(new_state primary)"
assert_history "${state}"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations;')" = "41"

legacy_secret="${fixture_dir}/legacy-webhook.secret"
printf '%s\n' 'whsec_0123456789abcdef0123456789abcdef0123456789abcdef' >"${legacy_secret}"
chmod 600 "${legacy_secret}"
legacy_fingerprint="$(printf '%s' 'whsec_0123456789abcdef0123456789abcdef0123456789abcdef' | shasum -a 256 | awk '{print $1}')"

sqlite3 "${state}/email.db" <<'SQL'
INSERT INTO messages (id,tenant_id,idempotency_key,kind,sender,recipient,subject,state,provider,created_at)
VALUES ('msg_migration','default','migration-fixture','transactional','sender@example.com','recipient@example.net','Migration','QUEUED','generic','2026-09-03T00:00:00Z');
INSERT INTO queue (message_id,state,last_reason_code,last_evidence_ref)
VALUES ('msg_migration','QUEUED','EMAIL_QUEUED','evidence:migration:queue');
INSERT INTO suppressions (tenant_id,recipient,scope,reason,evidence_ref,created_at)
VALUES ('default','blocked@example.net','tenant','complaint','evidence:migration:suppression','2026-09-03T00:00:00Z');
INSERT INTO reputation_snapshots (id,tenant_id,domain,destination,message_kind,prior_state,state,metrics_json,reason_codes_json,limits_json,manual_release_required,source_key,result_json,created_at)
VALUES ('rep_migration','default','example.com','google','transactional','NEW','WATCH','{}','["REPUTATION_FIXTURE"]','{}',0,'migration-fixture','{}','2026-09-03T00:00:00Z');
SQL
sqlite3 "${state}/email.db" "INSERT INTO webhooks (id,tenant_id,name,url,event_types_json,secret_path,fingerprint,state,fixture_loopback,created_at,updated_at) VALUES ('em_wh_legacy','default','legacy','https://hooks.example.net/email','[\"email.accepted\"]','${legacy_secret}','${legacy_fingerprint}','ACTIVE',0,'2026-09-03T00:00:00Z','2026-09-03T00:00:00Z'); DELETE FROM signing_keys; DROP TABLE signing_keys; DROP TABLE unsubscribe_configs; DROP TABLE provider_reporter_policies; DROP TABLE send_limit_decisions; DROP TABLE send_limit_buckets; DROP TABLE send_limit_policies; DROP TABLE send_limit_lock; DELETE FROM schema_migrations WHERE version>=35;"
before="$(sqlite3 "${state}/email.db" "SELECT (SELECT COUNT(*) FROM queue)||'|'||(SELECT COUNT(*) FROM suppressions)||'|'||(SELECT COUNT(*) FROM reputation_snapshots);")"
set +e
failure="$(KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_MIGRATION_FIXTURE=1 KUJO_EMAIL_MIGRATION_FAIL_BEFORE_VERSION=35 "${repo_dir}/bin/kujo-email" queue status 2>&1)"
failure_code="$?"
set -e
test "${failure_code}" = "4"
rg -q 'EMAIL_SCHEMA_MIGRATION_FIXTURE_INTERRUPTED' <<<"${failure}"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=35;')" = "0"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=36;')" = "0"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=37;')" = "0"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=38;')" = "0"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=39;')" = "0"
test "$(sqlite3 "${state}/email.db" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name IN ('signing_keys','unsubscribe_configs','provider_reporter_policies','send_limit_lock','send_limit_policies','send_limit_buckets','send_limit_decisions');")" = "0"
test "$(sqlite3 "${state}/email.db" "SELECT (SELECT COUNT(*) FROM queue)||'|'||(SELECT COUNT(*) FROM suppressions)||'|'||(SELECT COUNT(*) FROM reputation_snapshots);")" = "${before}"

KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" queue status >"${fixture_dir}/recovered.json"
rg -q '"ok": true' "${fixture_dir}/recovered.json"
assert_history "${state}"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" migration status >"${fixture_dir}/migration-status-a.json"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" migration status >"${fixture_dir}/migration-status-b.json"
cmp "${fixture_dir}/migration-status-a.json" "${fixture_dir}/migration-status-b.json"
python3 -c 'import json,jsonschema,sys; payload=json.load(open(sys.argv[1])); jsonschema.validate(payload["data"],json.load(open(sys.argv[2]))); assert payload["command"] == "migration.status"; assert payload["data"]["state"] == "CURRENT"; assert payload["data"]["current_version"] == payload["data"]["target_version"] == 41; assert payload["data"]["migration_required"] is False' "${fixture_dir}/migration-status-a.json" "${repo_dir}/schemas/migration-status.schema.json"
test -z "$(rg -io 'password|private.key|secret' "${fixture_dir}/migration-status-a.json" || true)"
test "$(sqlite3 "${state}/email.db" "SELECT state||'|'||last_reason_code||'|'||last_evidence_ref FROM queue WHERE message_id='msg_migration';")" = 'QUEUED|EMAIL_QUEUED|evidence:migration:queue'
test "$(sqlite3 "${state}/email.db" "SELECT reason||'|'||evidence_ref FROM suppressions WHERE recipient='blocked@example.net';")" = 'complaint|evidence:migration:suppression'
test "$(sqlite3 "${state}/email.db" "SELECT state||'|'||source_key FROM reputation_snapshots WHERE id='rep_migration';")" = 'WATCH|migration-fixture'
test "$(sqlite3 "${state}/email.db" "SELECT purpose||'|'||owner_id||'|'||state||'|'||fingerprint FROM signing_keys WHERE owner_id='em_wh_legacy';")" = "webhook|em_wh_legacy|ACTIVE|${legacy_fingerprint}"

KUJO_EMAIL_LEGACY_DB="${state}/email.db" "${KUJO_BIN}" run "${repo_dir}/tests/migration_legacy_probe.kujo" >"${fixture_dir}/legacy-vm.json"
KUJO_EMAIL_LEGACY_DB="${state}/email.db" "${KUJO_BIN}" run --interpreter "${repo_dir}/tests/migration_legacy_probe.kujo" >"${fixture_dir}/legacy-interpreter.json"
cmp "${fixture_dir}/legacy-vm.json" "${fixture_dir}/legacy-interpreter.json"
rg -q 'msg_migration' "${fixture_dir}/legacy-vm.json"
rg -q 'blocked@example.net' "${fixture_dir}/legacy-vm.json"
rg -q 'migration-fixture' "${fixture_dir}/legacy-vm.json"

sqlite3 "${state}/email.db" 'DELETE FROM schema_migrations WHERE version>=39;'
blob_schema_before="$(sqlite3 "${state}/email.db" "SELECT sql FROM sqlite_master WHERE type='table' AND name='message_blobs';")"
set +e
blob_failure="$(KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_MIGRATION_FIXTURE=1 KUJO_EMAIL_MIGRATION_FAIL_BEFORE_VERSION=39 "${repo_dir}/bin/kujo-email" queue status 2>&1)"
blob_failure_code="$?"
set -e
test "${blob_failure_code}" = "4"
rg -q 'EMAIL_SCHEMA_MIGRATION_FIXTURE_INTERRUPTED' <<<"${blob_failure}"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=39;')" = "0"
test "$(sqlite3 "${state}/email.db" "SELECT sql FROM sqlite_master WHERE type='table' AND name='message_blobs';")" = "${blob_schema_before}"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" queue status >"${fixture_dir}/concurrent-a.json" &
pid_a="$!"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" queue status >"${fixture_dir}/concurrent-b.json" &
pid_b="$!"
wait "${pid_a}"
wait "${pid_b}"
test "$(sqlite3 "${state}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=39;')" = "1"
rg -q '"ok": true' "${fixture_dir}/concurrent-a.json"
rg -q '"ok": true' "${fixture_dir}/concurrent-b.json"

sqlite3 "${state}/email.db" 'DROP TABLE reputation_release_coverage; DROP TABLE reputation_releases; DELETE FROM schema_migrations WHERE version=41;'
set +e
release_failure="$(KUJO_EMAIL_STATE_DIR="${state}" KUJO_EMAIL_ALLOW_MIGRATION_FIXTURE=1 KUJO_EMAIL_MIGRATION_FAIL_BEFORE_VERSION=41 "${repo_dir}/bin/kujo-email" queue status 2>&1)"
release_failure_code="$?"
set -e
test "${release_failure_code}" = "4"
rg -q 'EMAIL_SCHEMA_MIGRATION_FIXTURE_INTERRUPTED' <<<"${release_failure}"
test "$(sqlite3 "${state}/email.db" "SELECT COUNT(*) FROM sqlite_master WHERE name IN ('reputation_releases','reputation_release_coverage');")" = "0"
test "$(sqlite3 "${state}/email.db" 'SELECT MAX(version) FROM schema_migrations;')" = "40"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" queue status >"${fixture_dir}/release-migrate-a.json" &
release_pid_a="$!"
KUJO_EMAIL_STATE_DIR="${state}" "${repo_dir}/bin/kujo-email" queue status >"${fixture_dir}/release-migrate-b.json" &
release_pid_b="$!"
wait "${release_pid_a}"
wait "${release_pid_b}"
assert_history "${state}"
rg -q '"ok": true' "${fixture_dir}/release-migrate-a.json"
rg -q '"ok": true' "${fixture_dir}/release-migrate-b.json"

mismatch="$(new_state mismatch)"
sqlite3 "${mismatch}/email.db" "DELETE FROM schema_migrations WHERE version>=39; UPDATE schema_migrations SET name='tampered' WHERE version=38;"
set +e
mismatch_out="$(KUJO_EMAIL_STATE_DIR="${mismatch}" "${repo_dir}/bin/kujo-email" queue status 2>&1)"
mismatch_code="$?"
set -e
test "${mismatch_code}" = "4"
rg -q 'EMAIL_SCHEMA_MIGRATION_NAME_MISMATCH' <<<"${mismatch_out}"
test "$(sqlite3 "${mismatch}/email.db" 'SELECT COUNT(*) FROM schema_migrations WHERE version=39;')" = "0"

gap="$(new_state gap)"
sqlite3 "${gap}/email.db" 'DELETE FROM schema_migrations WHERE version IN (20,39,40,41);'
set +e
gap_out="$(KUJO_EMAIL_STATE_DIR="${gap}" "${repo_dir}/bin/kujo-email" queue status 2>&1)"
gap_code="$?"
set -e
test "${gap_code}" = "4"
rg -q 'EMAIL_SCHEMA_MIGRATION_HISTORY_GAP' <<<"${gap_out}"

future="$(new_state future)"
sqlite3 "${future}/email.db" "INSERT INTO schema_migrations VALUES (42,'future-schema','2026-09-03T00:00:00Z');"
set +e
future_out="$(KUJO_EMAIL_STATE_DIR="${future}" "${repo_dir}/bin/kujo-email" queue status 2>&1)"
future_code="$?"
set -e
test "${future_code}" = "4"
rg -q 'EMAIL_SCHEMA_VERSION_NEWER_THAN_RUNTIME' <<<"${future_out}"

echo "ordered migration tests: passed (including v41 rollback and concurrent recovery)"
