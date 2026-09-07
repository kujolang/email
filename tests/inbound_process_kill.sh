#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
server_pid=""
client_pid=""

cleanup() {
  if [[ -n "${client_pid}" ]] && kill -0 "${client_pid}" 2>/dev/null; then kill "${client_pid}" 2>/dev/null || true; fi
  if [[ -n "${server_pid}" ]] && kill -0 "${server_pid}" 2>/dev/null; then kill "${server_pid}" 2>/dev/null || true; fi
  wait "${client_pid}" 2>/dev/null || true
  wait "${server_pid}" 2>/dev/null || true
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"
export KUJO_EMAIL_NOW="2026-09-05T00:00:00Z"
export KUJO_EMAIL_ALLOW_SMTP_FIXTURE=1

openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
  -keyout "${fixture_dir}/key.pem" -out "${fixture_dir}/cert.pem" \
  >"${fixture_dir}/openssl.log" 2>&1
chmod 600 "${fixture_dir}/key.pem"

free_port() {
  python3 - <<'PY'
import socket
sock = socket.socket()
sock.bind(("127.0.0.1", 0))
print(sock.getsockname()[1])
sock.close()
PY
}

run_case() {
  local case_name="$1"
  export KUJO_EMAIL_STATE_DIR="${fixture_dir}/${case_name}-state"
  local marker="${fixture_dir}/${case_name}.marker"
  local port
  port="$(free_port)"

  "${repo_dir}/bin/kujo-email" init example.com >/dev/null
  "${repo_dir}/bin/kujo-email" server smtp-inbound \
    --host 127.0.0.1 --port "${port}" --smtp-host mail.example.com \
    --max-connections 1 --certificate-path "${fixture_dir}/cert.pem" \
    --private-key-path "${fixture_dir}/key.pem" --read-timeout-ms 60000 \
    --write-timeout-ms 60000 >"${fixture_dir}/${case_name}-server.json" \
    2>"${fixture_dir}/${case_name}-server.err" &
  server_pid="$!"

  python3 - "${port}" "${fixture_dir}/cert.pem" "${marker}" "${case_name}" <<'PY' &
import smtplib
import ssl
import sys
import time
from pathlib import Path

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])
marker = Path(sys.argv[3])
case_name = sys.argv[4]

client = None
startup_deadline = time.monotonic() + 60
while time.monotonic() < startup_deadline:
    try:
        client = smtplib.SMTP("localhost", port, timeout=60)
        break
    except OSError:
        time.sleep(0.025)
if client is None:
    raise SystemExit("SMTP process-kill fixture did not start")
assert client.ehlo("client.example.net")[0] == 250
assert client.starttls(context=context)[0] == 220
assert client.ehlo("client.example.net")[0] == 250
assert client.mail("sender@remote.test")[0] == 250
assert client.rcpt("user@example.com")[0] == 250
assert client.docmd("DATA")[0] == 354
if case_name == "partial-headers":
    payload = b"From: sender@remote.test\r\nTo: user@example.com\r\nSubject: interrupted"
else:
    payload = (
        b"From: sender@remote.test\r\nTo: user@example.com\r\n"
        b"Subject: interrupted body\r\nContent-Type: text/plain\r\n\r\n"
        + (b"bounded-body-line\r\n" * 4096)
    )
client.sock.sendall(payload)
marker.write_text(str(len(payload)) + "\n", encoding="ascii")
time.sleep(300)
PY
  client_pid="$!"

  # Allow listener startup before waiting for the interrupted DATA marker.
  # The SMTP read/write limits remain 60 seconds after connection.
  for _ in $(seq 1 3600); do
    [[ -s "${marker}" ]] && break
    kill -0 "${server_pid}" 2>/dev/null || break
    kill -0 "${client_pid}" 2>/dev/null || break
    sleep 0.025
  done
  test -s "${marker}"
  local expected_captured=16
  if [[ "${case_name}" == "partial-body" ]]; then expected_captured=4096; fi
  local live_spool=""
  local live_size=0
  for _ in $(seq 1 800); do
    live_spool="$(find "${KUJO_EMAIL_STATE_DIR}/smtp-spool" -maxdepth 1 -type f -name '.kujo-private-spool-*.tmp' -print -quit 2>/dev/null || true)"
    if [[ -n "${live_spool}" ]]; then live_size="$(wc -c <"${live_spool}" | tr -d ' ')"; fi
    [[ "${live_size}" -ge "${expected_captured}" ]] && break
    kill -0 "${server_pid}" 2>/dev/null || break
    sleep 0.025
  done
  test "${live_size}" -ge "${expected_captured}"
  kill -9 "${server_pid}"
  wait "${server_pid}" 2>/dev/null || true
  server_pid=""
  kill "${client_pid}" 2>/dev/null || true
  wait "${client_pid}" 2>/dev/null || true
  client_pid=""

  test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" 'SELECT COUNT(*) FROM inbound_messages;')" = "0"
  local spool
  spool="$(find "${KUJO_EMAIL_STATE_DIR}/smtp-spool" -maxdepth 1 -type f -name '.kujo-private-spool-*.tmp')"
  test -n "${spool}"
  test "$(python3 "${repo_dir}/tests/file_stat.py" mode "${spool}")" = "600"
  local captured_bytes
  captured_bytes="$(wc -c <"${spool}" | tr -d ' ')"
  test "${captured_bytes}" -gt 0
  test "${captured_bytes}" -le "$(<"${marker}")"
  python3 - "${spool}" <<'PY'
import os
import sys
os.utime(sys.argv[1], (1000, 1000))
PY

  local plan
  plan="$("${repo_dir}/bin/kujo-email" server spool-recover --now-epoch 10000 --min-age-seconds 3600)"
  rg -q 'SMTP_STALE_SPOOL_UNREFERENCED' <<<"${plan}"
  rg -q '"action": "QUARANTINE"' <<<"${plan}"
  local applied
  applied="$("${repo_dir}/bin/kujo-email" server spool-recover --now-epoch 10000 --min-age-seconds 3600 --apply)"
  rg -q 'SMTP_STALE_SPOOL_QUARANTINED' <<<"${applied}"
  test ! -e "${spool}"
  test "$(sqlite3 "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT COUNT(*) FROM smtp_spool_recoveries WHERE state='QUARANTINED' AND length(sha256)=64;")" = "1"
  test "$(find "${KUJO_EMAIL_STATE_DIR}/smtp-spool/quarantine" -type f -name '*.eml' | wc -l | tr -d ' ')" = "1"
}

run_case partial-headers
run_case partial-body

echo "inbound SMTP real process-kill recovery tests: 20 passed"
