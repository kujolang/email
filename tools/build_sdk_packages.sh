#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ $# -ne 1 || -z "$1" ]]; then
  printf 'usage: tools/build_sdk_packages.sh <empty-output-directory>\n' >&2
  exit 2
fi
output_dir="$1"
if [[ -e "${output_dir}" ]] && [[ -n "$(find "${output_dir}" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
  printf 'output directory must be empty\n' >&2
  exit 2
fi
mkdir -p "${output_dir}"
output_dir="$(cd "${output_dir}" && pwd)"
stage_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-sdk-build.XXXXXX")"
trap 'rm -rf "${stage_dir}"' EXIT

export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1704067200}"
export PYTHONHASHSEED=0

mkdir -p "${stage_dir}/python" "${stage_dir}/python-dist" "${stage_dir}/typescript"
cp -R "${repo_dir}/sdk/python/." "${stage_dir}/python/"
python3 -m build --no-isolation --wheel --sdist --outdir "${stage_dir}/python-dist" "${stage_dir}/python" >&2
cp "${stage_dir}/python-dist/kujo_email-0.1.0-py3-none-any.whl" "${output_dir}/"
python3 "${repo_dir}/tools/normalize_python_sdist.py" \
  "${stage_dir}/python-dist/kujo-email-0.1.0.tar.gz" "${output_dir}/kujo-email-0.1.0.tar.gz"

cp -R "${repo_dir}/sdk/typescript/." "${stage_dir}/typescript/"
npm --prefix "${stage_dir}/typescript" run build >&2
npm pack "${stage_dir}/typescript" --pack-destination "${output_dir}" >&2

python3 - "${output_dir}" <<'PY'
from hashlib import sha256
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
artifacts = []
for path in sorted(root.iterdir(), key=lambda item: item.name):
    if path.is_file():
        artifacts.append({"name": path.name, "sha256": sha256(path.read_bytes()).hexdigest(), "size": path.stat().st_size})
if [item["name"] for item in artifacts] != ["kujo-email-0.1.0.tar.gz", "kujo_email-0.1.0-py3-none-any.whl", "kujolang-email-0.1.0.tgz"]:
    raise SystemExit("unexpected SDK artifact set")
print(json.dumps({"artifacts": artifacts, "schema": "dev.kujolang.email.sdk-packages.v1"}, separators=(",", ":"), sort_keys=True))
PY
