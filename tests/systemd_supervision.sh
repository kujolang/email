#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/kujo-email-systemd.XXXXXX")"
child_pid=""
cleanup() {
  if [[ -n "${child_pid}" ]] && kill -0 "${child_pid}" 2>/dev/null; then
    kill "${child_pid}" 2>/dev/null || true
    wait "${child_pid}" 2>/dev/null || true
  fi
  rm -rf "${fixture_dir}"
}
trap cleanup EXIT

"${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}" run "${repo_dir}/tests/deployment_systemd_schema.kujo" --interpreter
launcher_result="$(KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}" \
  KUJO_EMAIL_ENTRY_PATH="${repo_dir}/tests/launcher_entry_fixture.kujo" \
  "${repo_dir}/bin/kujo-email" supervision-probe)"
test "${launcher_result}" = "EMAIL_LAUNCHER_ENTRY_OVERRIDE_OK"

python3 - "${repo_dir}/deploy/systemd" <<'PY'
from pathlib import Path
import re
import sys
import json

root = Path(sys.argv[1])
launcher = root.parent.parent / "bin" / "kujo-email"
assert 'KUJO_EMAIL_ENTRY_PATH="${KUJO_EMAIL_ENTRY_PATH:-${REPO_DIR}/src/main.kujo}"' in launcher.read_text()
services = sorted(root.glob("*.service"))
assert [item.name for item in services] == [
    "kujo-email-https.service",
    "kujo-email-scheduler.service",
    "kujo-email-smtp-inbound.service",
    "kujo-email-smtp-submission.service",
    "kujo-email-webhook.service",
]
env = {}
for raw in (root / "kujo-email.env.example").read_text().splitlines():
    if raw and not raw.startswith("#"):
        key, value = raw.split("=", 1)
        assert key.startswith("KUJO_EMAIL_") or key == "KUJO_BIN"
        assert not re.search(r"(SECRET|PASSWORD|TOKEN|PRIVATE_KEY)=", raw)
        env[key] = value

common = {
    "User=kujo-email", "Group=kujo-email", "UMask=0077",
    "WorkingDirectory=/usr/lib/kujo-email",
    "StateDirectory=kujo-email", "StateDirectoryMode=0700",
    "Restart=always", "KillMode=mixed", "NoNewPrivileges=true",
    "PrivateDevices=true", "PrivateTmp=true", "ProtectSystem=strict",
    "ProtectHome=true", "RestrictSUIDSGID=true", "RestrictNamespaces=true",
    "RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX",
    "ReadWritePaths=/var/lib/kujo-email",
}
for service in services:
    text = service.read_text()
    unfolded = re.sub(r"\\\n\s*", " ", text)
    for required in common:
        assert required in text, (service.name, required)
    assert "ExecStartPre=/usr/bin/kujo-email server control resume" in unfolded
    assert "ExecStop=/usr/libexec/kujo-email/kujo-email-drain" in unfolded
    assert " --apply" in unfolded
    assert "sh -c" not in text and "/bin/bash" not in text
    assert "KUJO_EMAIL_ALLOW_" not in text
    assert "--collect-results" not in text
    assert "EnvironmentFile=/etc/kujo-email/email.env" in text
    references = set(re.findall(r"\$\{([A-Z0-9_]+)\}", text))
    assert references <= set(env) | {"MAINPID"}, (service.name, sorted(references - set(env) - {"MAINPID"}))

for name in ("kujo-email-https.service", "kujo-email-smtp-inbound.service", "kujo-email-smtp-submission.service"):
    text = (root / name).read_text()
    assert "CapabilityBoundingSet=CAP_NET_BIND_SERVICE" in text
    assert "AmbientCapabilities=CAP_NET_BIND_SERVICE" in text
scheduler = (root / "kujo-email-scheduler.service").read_text()
assert "CapabilityBoundingSet=\n" in scheduler
assert "KUJO_EMAIL_ENABLE_LIVE_DELIVERY=1" in scheduler
assert "--max-messages 0" in re.sub(r"\\\n\s*", " ", scheduler)
webhook = (root / "kujo-email-webhook.service").read_text()
assert "CapabilityBoundingSet=\n" in webhook
assert "KUJO_EMAIL_ENABLE_WEBHOOK_SERVICE=1" in webhook
assert "--max-deliveries 0" in re.sub(r"\\\n\s*", " ", webhook)
assert "KUJO_EMAIL_ENABLE_LIVE_DELIVERY" not in webhook
inbound = (root / "kujo-email-smtp-inbound.service").read_text()
assert "KUJO_EMAIL_ENABLE_SMTP_SERVICE=1" in inbound
assert "--malware-scanner ${KUJO_EMAIL_MALWARE_SCANNER}" in re.sub(r"\\\n\s*", " ", inbound)
https = (root / "kujo-email-https.service").read_text()
assert "KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1" in https
target = (root / "kujo-email.target").read_text()
for service in services:
    assert service.name in target
assert (root / "kujo-email.sysusers").read_text().startswith("# Type")
manifest = json.loads((root / "manifest.json").read_text())
assert manifest["schema"] == "dev.kujolang.email.deployment-systemd.v1"
assert manifest["production_ready"] is False
assert manifest["secret_values_included"] is False
assert sorted(item["unit"] for item in manifest["services"]) == [item.name for item in services]
for item in manifest["services"]:
    unit_text = (root / item["unit"]).read_text()
    assert item["id_template"] in unit_text
    assert item["gate"] in unit_text
    assert f" {item['drain_timeout_seconds']}\n" in unit_text
PY

mock="${fixture_dir}/kujo-email"
cat >"${mock}" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >"${KUJO_EMAIL_DRAIN_CAPTURE}"
SH
chmod 700 "${mock}"

if KUJO_EMAIL_EXECUTABLE="${mock}" KUJO_EMAIL_DRAIN_CAPTURE="${fixture_dir}/invalid" \
  "${repo_dir}/deploy/systemd/kujo-email-drain" 'bad service' 1 2 >/dev/null 2>&1; then
  printf 'invalid drain arguments unexpectedly accepted\n' >&2
  exit 1
fi

sleep 30 &
child_pid="$!"
KUJO_EMAIL_EXECUTABLE="${mock}" KUJO_EMAIL_DRAIN_CAPTURE="${fixture_dir}/drain" \
  "${repo_dir}/deploy/systemd/kujo-email-drain" 'scheduler:outbound' "${child_pid}" 5 &
drain_pid="$!"
for _ in $(seq 1 100); do
  [[ -s "${fixture_dir}/drain" ]] && break
  sleep 0.02
done
rg -q '^server control drain --service-id scheduler:outbound --reason systemd-stop --apply$' "${fixture_dir}/drain"
kill "${child_pid}"
wait "${child_pid}" 2>/dev/null || true
child_pid=""
wait "${drain_pid}"

sleep 30 &
child_pid="$!"
set +e
KUJO_EMAIL_EXECUTABLE="${mock}" KUJO_EMAIL_DRAIN_CAPTURE="${fixture_dir}/timeout" \
  "${repo_dir}/deploy/systemd/kujo-email-drain" 'https:0.0.0.0:443' "${child_pid}" 1 >/dev/null 2>"${fixture_dir}/timeout.err"
timeout_status="$?"
set -e
test "${timeout_status}" -eq 1
rg -q 'did not drain within 1 seconds' "${fixture_dir}/timeout.err"
kill "${child_pid}"
wait "${child_pid}" 2>/dev/null || true
child_pid=""

printf 'systemd supervision contract tests: 60 passed\n'
