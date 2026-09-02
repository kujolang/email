#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT
export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY="${fixture_dir}/private.pem"
export KUJO_EMAIL_DKIM_TEST_PUBLIC_KEY="${fixture_dir}/public.pem"
export KUJO_EMAIL_DKIM_SIGNING_INPUT="${fixture_dir}/signing-input.bin"
export KUJO_EMAIL_DKIM_SIGNATURE_B64="${fixture_dir}/signature.b64"
export KUJO_EMAIL_DKIM_BODY_HASH="${fixture_dir}/body-hash.txt"
export KUJO_EMAIL_DKIM_BODY_PATH="${fixture_dir}/body.txt"

openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 \
  -out "${KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY}" >"${fixture_dir}/openssl.log" 2>&1
openssl pkey -in "${KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY}" -pubout \
  -out "${KUJO_EMAIL_DKIM_TEST_PUBLIC_KEY}" >>"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${KUJO_EMAIL_DKIM_TEST_PRIVATE_KEY}"

"${KUJO_BIN}" run "${repo_dir}/tests/dkim_test.kujo"
KUJO_EMAIL_DKIM_BODY_PATH="${fixture_dir}/body-interpreter.txt" \
KUJO_EMAIL_DKIM_SIGNING_INPUT="${fixture_dir}/signing-input-interpreter.bin" \
KUJO_EMAIL_DKIM_SIGNATURE_B64="${fixture_dir}/signature-interpreter.b64" \
KUJO_EMAIL_DKIM_BODY_HASH="${fixture_dir}/body-hash-interpreter.txt" \
  "${KUJO_BIN}" run --interpreter "${repo_dir}/tests/dkim_test.kujo"
openssl base64 -d -A -in "${KUJO_EMAIL_DKIM_SIGNATURE_B64}" -out "${fixture_dir}/signature.bin"
openssl dgst -sha256 -verify "${KUJO_EMAIL_DKIM_TEST_PUBLIC_KEY}" \
  -signature "${fixture_dir}/signature.bin" "${KUJO_EMAIL_DKIM_SIGNING_INPUT}" \
  | rg -q '^Verified OK$'
python3 - "${KUJO_EMAIL_DKIM_BODY_HASH}" <<'PY'
import base64
import hashlib
import pathlib
import sys

expected = pathlib.Path(sys.argv[1]).read_text(encoding="ascii")
actual = base64.b64encode(hashlib.sha256(b"Thanks for your order\r\n").digest()).decode("ascii")
if actual != expected:
    raise SystemExit("independent body hash mismatch")
PY
cmp "${fixture_dir}/signing-input.bin" "${fixture_dir}/signing-input-interpreter.bin"
cmp "${fixture_dir}/signature.b64" "${fixture_dir}/signature-interpreter.b64"
cmp "${fixture_dir}/body-hash.txt" "${fixture_dir}/body-hash-interpreter.txt"
echo "dkim interoperability and VM/interpreter parity tests: 6 passed"
