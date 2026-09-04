#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-sdk-packaging.XXXXXX")"
trap 'rm -rf "${fixture_dir}"' EXIT

export SOURCE_DATE_EPOCH=1704067200
"${repo_dir}/tools/build_sdk_packages.sh" "${fixture_dir}/dist-a" >"${fixture_dir}/receipt-a.json" 2>"${fixture_dir}/build-a.log"
"${repo_dir}/tools/build_sdk_packages.sh" "${fixture_dir}/dist-b" >"${fixture_dir}/receipt-b.json" 2>"${fixture_dir}/build-b.log"
cmp "${fixture_dir}/receipt-a.json" "${fixture_dir}/receipt-b.json"
for artifact in kujo-email-0.1.0.tar.gz kujo_email-0.1.0-py3-none-any.whl kujolang-email-0.1.0.tgz; do
  cmp "${fixture_dir}/dist-a/${artifact}" "${fixture_dir}/dist-b/${artifact}"
done

python_wheel="${fixture_dir}/dist-a/kujo_email-0.1.0-py3-none-any.whl"
python_sdist="${fixture_dir}/dist-a/kujo-email-0.1.0.tar.gz"
python3 -m venv "${fixture_dir}/python-venv"
"${fixture_dir}/python-venv/bin/pip" install --no-index "${python_wheel}" >"${fixture_dir}/pip.log" 2>&1
"${fixture_dir}/python-venv/bin/python" - <<'PY'
from kujo_email import Client, Message, __version__

assert __version__ == "0.1.0"
payload = Message("Billing@EXAMPLE.COM", "Customer@EXAMPLE.NET", "transactional", "Receipt", "Thanks").payload()
assert payload["from"] == "Billing@example.com"
assert payload["to"] == ["Customer@example.net"]
assert Client.__module__ == "kujo_email"
PY
python3 - "${python_wheel}" "${python_sdist}" <<'PY'
import sys, tarfile, zipfile

with zipfile.ZipFile(sys.argv[1]) as archive:
    names = set(archive.namelist())
    assert "kujo_email.py" in names
    assert any(name.endswith(".dist-info/LICENSE") for name in names)
    assert any(name.endswith(".dist-info/METADATA") for name in names)
with tarfile.open(sys.argv[2], "r:gz") as archive:
    names = set(archive.getnames())
    assert "kujo-email-0.1.0/kujo_email.py" in names
    assert "kujo-email-0.1.0/LICENSE" in names
PY

typescript_pack="${fixture_dir}/dist-a/kujolang-email-0.1.0.tgz"
mkdir -p "${fixture_dir}/node-consumer"
printf '{"private":true}\n' >"${fixture_dir}/node-consumer/package.json"
npm --prefix "${fixture_dir}/node-consumer" install --ignore-scripts --no-audit --no-fund "${typescript_pack}" \
  >"${fixture_dir}/npm-install.log" 2>&1
node - "${fixture_dir}/node-consumer" <<'JS'
const root = process.argv[2];
const sdk = require(root + "/node_modules/@kujolang/email");
if (sdk.VERSION !== "0.1.0") throw new Error("package version export mismatch");
if (typeof sdk.KujoEmailClient !== "function") throw new Error("client export missing");
JS
tar -tzf "${typescript_pack}" >"${fixture_dir}/typescript-contents.txt"
rg -qx 'package/dist/index.js' "${fixture_dir}/typescript-contents.txt"
rg -qx 'package/dist/index.d.ts' "${fixture_dir}/typescript-contents.txt"
rg -qx 'package/LICENSE' "${fixture_dir}/typescript-contents.txt"
if rg -q 'package/index.ts|node_modules|credential' "${fixture_dir}/typescript-contents.txt"; then exit 1; fi

python3 - "${repo_dir}" "${fixture_dir}/receipt-a.json" <<'PY'
import json, pathlib, re, sys

root = pathlib.Path(sys.argv[1])
kujo_version = re.search(r'^version = "([^"]+)"$', (root / "kujo.toml").read_text(), re.MULTILINE).group(1)
python_version = re.search(r'^version = ([^\n]+)$', (root / "sdk/python/setup.cfg").read_text(), re.MULTILINE).group(1).strip()
typescript_version = json.loads((root / "sdk/typescript/package.json").read_text())["version"]
receipt = json.loads(pathlib.Path(sys.argv[2]).read_text())
assert kujo_version == python_version == typescript_version == "0.1.0"
assert receipt["schema"] == "dev.kujolang.email.sdk-packages.v1"
assert len(receipt["artifacts"]) == 3
PY
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1])),json.load(open(sys.argv[2])))' \
  "${fixture_dir}/receipt-a.json" "${repo_dir}/schemas/sdk-packages.schema.json"

printf 'reproducible SDK packaging tests: 25 passed\n'
