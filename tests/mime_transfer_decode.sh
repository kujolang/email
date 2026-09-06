#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KUJO_BIN="${KUJO_BIN:-kujo}"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-mime-decode.XXXXXX")"
trap 'rm -rf "${fixture_dir}"' EXIT

python3 - "${fixture_dir}" <<'PY'
from base64 import b64encode
from hashlib import sha256
from pathlib import Path
import sys

root = Path(sys.argv[1])

def message(name, headers, body):
    root_headers = "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: sender@example.net\r\n"
    wire = (root_headers + headers + "\r\n\r\n").encode("ascii") + body
    path = root / name
    path.write_bytes(wire)
    return path

def wrapped_base64(payload):
    encoded = b64encode(payload)
    return b"\r\n".join(encoded[i:i + 76] for i in range(0, len(encoded), 76)) + b"\r\n"

payload = ("Kujo café transfer evidence.\n" * 4096).encode("utf-8")
base64 = message(
    "base64.eml",
    "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64",
    wrapped_base64(payload),
)
(root / "base64.decoded.sha256").write_text(sha256(payload).hexdigest())
(root / "base64.decoded.size").write_text(str(len(payload)))

quoted_payload = "café ok\r\n".encode("utf-8")
quoted = message(
    "quoted.eml",
    "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: quoted-printable",
    b"caf=C3=A9=20ok\r\n",
)
(root / "quoted.decoded.sha256").write_text(sha256(quoted_payload).hexdigest())
(root / "quoted.decoded.size").write_text(str(len(quoted_payload)))

message("invalid-base64.eml", "Content-Type: text/plain\r\nContent-Transfer-Encoding: base64", b"AAAA=bad\r\n")
message("invalid-quoted.eml", "Content-Type: text/plain\r\nContent-Transfer-Encoding: quoted-printable", b"unsafe \r\n")
message("executable.eml", "Content-Type: application/octet-stream\r\nContent-Transfer-Encoding: base64", wrapped_base64(b"MZ" + b"\x00" * 30))
message("invalid-utf8.eml", "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64", wrapped_base64(b"\xff"))
message("unsupported-charset.eml", "Content-Type: text/plain; charset=x-kujo-unknown\r\nContent-Transfer-Encoding: quoted-printable", b"plain\r\n")
message("archive.eml", "Content-Type: application/zip\r\nContent-Transfer-Encoding: base64\r\nContent-Disposition: attachment; filename=sample.zip", wrapped_base64(b"PK\x03\x04" + b"fixture"))
message("binary.eml", "Content-Type: application/octet-stream\r\nContent-Transfer-Encoding: binary", b"\x00\xff")
message("long-base64.eml", "Content-Type: application/octet-stream\r\nContent-Transfer-Encoding: base64", b"A" * 80 + b"\r\n")
message("long-quoted.eml", "Content-Type: text/plain\r\nContent-Transfer-Encoding: quoted-printable", b"a" * 77 + b"\r\n")
message("text-nul.eml", "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64", wrapped_base64(b"safe\x00unsafe"))
message("latin1.eml", "Content-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: quoted-printable", b"caf=E9\r\n")
message("windows-1252.eml", "Content-Type: text/plain; charset=windows-1252\r\nContent-Transfer-Encoding: base64", wrapped_base64(b"Price \x80\r\n"))
shift_jis = "こんにちは".encode("shift_jis")
message("shift-jis.eml", "Content-Type: text/plain; charset=shift_jis\r\nContent-Transfer-Encoding: quoted-printable", b"".join(f"={byte:02X}".encode("ascii") for byte in shift_jis) + b"\r\n")
message("invalid-shift-jis.eml", "Content-Type: text/plain; charset=shift_jis\r\nContent-Transfer-Encoding: quoted-printable", b"=82\r\n")
PY

args=()
append_fixture() {
  local path="$1"
  args+=("${path}" "$(python3 "${repo_dir}/tests/file_stat.py" size "${path}")" "$(shasum -a 256 "${path}" | awk '{print $1}')")
}

append_fixture "${fixture_dir}/base64.eml"
args+=("$(<"${fixture_dir}/base64.decoded.sha256")" "$(<"${fixture_dir}/base64.decoded.size")")
append_fixture "${fixture_dir}/quoted.eml"
args+=("$(<"${fixture_dir}/quoted.decoded.sha256")" "$(<"${fixture_dir}/quoted.decoded.size")")
append_fixture "${fixture_dir}/invalid-base64.eml"
append_fixture "${fixture_dir}/invalid-quoted.eml"
append_fixture "${fixture_dir}/executable.eml"
append_fixture "${fixture_dir}/invalid-utf8.eml"
append_fixture "${fixture_dir}/unsupported-charset.eml"
append_fixture "${fixture_dir}/archive.eml"
append_fixture "${fixture_dir}/binary.eml"
append_fixture "${fixture_dir}/long-base64.eml"
append_fixture "${fixture_dir}/long-quoted.eml"
append_fixture "${fixture_dir}/text-nul.eml"
append_fixture "${fixture_dir}/latin1.eml"
append_fixture "${fixture_dir}/windows-1252.eml"
append_fixture "${fixture_dir}/shift-jis.eml"
append_fixture "${fixture_dir}/invalid-shift-jis.eml"

vm_output="$("${KUJO_BIN}" run "${repo_dir}/tests/mime_transfer_decode_test.kujo" -- "${args[@]}")"
interpreter_output="$("${KUJO_BIN}" run --interpreter "${repo_dir}/tests/mime_transfer_decode_test.kujo" -- "${args[@]}")"
test "${vm_output}" = "${interpreter_output}"
rg -q '"schema":"dev.kujolang.email.mime-inspection-evidence.v1"' <<<"${vm_output}"
if rg -q 'prefix|Kujo café transfer evidence' <<<"${vm_output}"; then exit 1; fi
python3 - "${vm_output}" <<'PY'
from hashlib import sha256
import json
import sys

evidence = json.loads(sys.argv[1])
assert evidence["latin1_text_sha256"] == sha256("café\r\n".encode()).hexdigest()
assert evidence["shift_jis_text_sha256"] == sha256("こんにちは\r\n".encode()).hexdigest()
PY
"${KUJO_BIN}" run "${repo_dir}/tests/mime_inspection_schema_test.kujo" -- "${args[@]}" >/dev/null
printf 'MIME transfer decode and inspection tests: 52 passed\n'
