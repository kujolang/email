#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KUJO_BIN="${KUJO_BIN:-kujo}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-mime-file.XXXXXX")"
trap 'rm -rf "${fixture_dir}"' EXIT

python3 - "${fixture_dir}" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
boundary = "kujo-stream-boundary"
large_body = b"x" * (4 * 1024 * 1024 + 37)
wire = (
    f"Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: sender@example.net\r\nContent-Type: multipart/mixed; boundary={boundary}\r\n\r\n"
    f"--{boundary}\r\nContent-Type: text/plain\r\n\r\n"
).encode() + large_body + (
    f"\r\n--{boundary}\r\nContent-Type: application/octet-stream\r\n"
    f"Content-Transfer-Encoding: 8bit\r\nContent-Disposition: attachment; filename=data.bin\r\n\r\n"
).encode() + b"\xff\x01" + f"\r\n--{boundary}--\r\n".encode()
(root / "large.eml").write_bytes(wire)
(root / "binary.eml").write_bytes(
    b"Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: sender@example.net\r\n"
    b"Content-Type: application/octet-stream\r\nContent-Transfer-Encoding: 8bit\r\n\r\n\xff\x01\r\n"
)
PY

large="${fixture_dir}/large.eml"
binary="${fixture_dir}/binary.eml"
"${KUJO_BIN}" run "${repo_dir}/tests/mime_file_test.kujo" -- \
  "${large}" "$(python3 "${repo_dir}/tests/file_stat.py" size "${large}")" "$(shasum -a 256 "${large}" | awk '{print $1}')" \
  "${binary}" "$(python3 "${repo_dir}/tests/file_stat.py" size "${binary}")" "$(shasum -a 256 "${binary}" | awk '{print $1}')"
