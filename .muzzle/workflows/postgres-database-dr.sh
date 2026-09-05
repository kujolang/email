#!/usr/bin/env bash
set -euo pipefail

KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/debug/kujo}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-private-aead.XXXXXX")"
trap 'rm -rf "${fixture_dir}"' EXIT
printf 'private database disaster recovery evidence\n' >"${fixture_dir}/plaintext"

"${KUJO_BIN}" check src/cluster_database_dr.kujo
"${KUJO_BIN}" check src/main.kujo
KUJO_EMAIL_DR_PLAINTEXT="${fixture_dir}/plaintext" KUJO_EMAIL_DR_ENCRYPTED="${fixture_dir}/encrypted" KUJO_EMAIL_DR_DECRYPTED="${fixture_dir}/decrypted" KUJO_EMAIL_DR_KEY='fixture-private-stream-aead-key-material-0000000000000001' "${KUJO_BIN}" run evidence/capability-gaps/private-stream-encryption-mode-gap.kujo --allow-fs --allow-env
KUJO_EMAIL_DR_PLAINTEXT="${fixture_dir}/plaintext" KUJO_EMAIL_DR_ENCRYPTED="${fixture_dir}/encrypted-interpreter" KUJO_EMAIL_DR_DECRYPTED="${fixture_dir}/decrypted-interpreter" KUJO_EMAIL_DR_KEY='fixture-private-stream-aead-key-material-0000000000000001' "${KUJO_BIN}" run evidence/capability-gaps/private-stream-encryption-mode-gap.kujo --interpreter --allow-fs --allow-env
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_database_dr.sh
python3 -m json.tool schemas/cluster-database-backup.schema.json >/dev/null
python3 -m json.tool schemas/cluster-database-dr-result.schema.json >/dev/null
python3 -m json.tool eval.postgres-database-dr.json >/dev/null
python3 -m json.tool specs/email-v1.spec.json >/dev/null
KUJO_BIN="${KUJO_BIN}" ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
KUJO="${KUJO_BIN}" /Users/robertdevore/.local/bin/packwrite validate
git diff --check
