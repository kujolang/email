#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  if [[ "${KUJO_EMAIL_KEEP_TEST_FIXTURE:-0}" = "1" ]]; then
    printf 'SMTP certificate reload fixture retained at %s\n' "${fixture_dir}" >&2
  else
    rm -rf "${fixture_dir}"
  fi
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-02T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1

port="$(python3 - <<'PY'
import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()
PY
)"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/live-key.pem" -out "${fixture_dir}/live-cert.pem" \
  >"${fixture_dir}/openssl-a.log" 2>&1
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/next-key.pem" -out "${fixture_dir}/next-cert.pem" \
  >"${fixture_dir}/openssl-b.log" 2>&1
chmod 600 "${fixture_dir}/live-key.pem" "${fixture_dir}/next-key.pem"
cp "${fixture_dir}/live-cert.pem" "${fixture_dir}/ca-a.pem"
cp "${fixture_dir}/live-cert.pem" "${fixture_dir}/mismatched-cert.pem"
cp "${fixture_dir}/next-cert.pem" "${fixture_dir}/ca-b.pem"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
"${repo_dir}/bin/kujo-email" server smtp-inbound \
  --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com --max-connections 3 \
  --certificate-path "${fixture_dir}/live-cert.pem" --private-key-path "${fixture_dir}/live-key.pem" \
  --read-timeout-ms 5000 --write-timeout-ms 5000 \
  >"${fixture_dir}/server.json" 2>"${fixture_dir}/server.err" &
server_pid="$!"

python3 - "${port}" "${fixture_dir}" <<'PY'
import hashlib
import os
import smtplib
import socket
import ssl
import sys
import time

port = int(sys.argv[1])
root = sys.argv[2]

def connect(ca_path):
    context = ssl.create_default_context(cafile=ca_path)
    client = None
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        try:
            client = smtplib.SMTP("localhost", port, timeout=5)
            break
        except OSError:
            time.sleep(0.05)
    assert client is not None
    assert client.ehlo("reload-client.example.net")[0] == 250
    assert client.starttls(context=context)[0] == 220
    cert = client.sock.getpeercert(binary_form=True)
    fingerprint = hashlib.sha256(cert).hexdigest()
    client.quit()
    return fingerprint

first = connect(os.path.join(root, "ca-a.pem"))
os.replace(os.path.join(root, "next-cert.pem"), os.path.join(root, "live-cert.pem"))
os.replace(os.path.join(root, "next-key.pem"), os.path.join(root, "live-key.pem"))
second = connect(os.path.join(root, "ca-b.pem"))
assert first != second

os.replace(os.path.join(root, "mismatched-cert.pem"), os.path.join(root, "live-cert.pem"))
with socket.create_connection(("127.0.0.1", port), timeout=5) as client:
    greeting = client.recv(512)
assert greeting in (b"", b"421 4.7.0 SMTP_TLS_CERTIFICATE_RELOAD_FAILED\r\n"), greeting
PY

wait "${server_pid}"
server_pid=""
rg -q 'SMTP_FIXTURE_SERVER_COMPLETE' "${fixture_dir}/server.json"
rg -q 'SMTP_TLS_CERTIFICATE_RELOAD_FAILED' "${fixture_dir}/server.json"
rg -q '"accepted_messages": 0' "${fixture_dir}/server.json"

echo "smtp certificate reload tests: 9 passed"
