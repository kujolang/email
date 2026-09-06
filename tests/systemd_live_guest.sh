#!/usr/bin/env bash
set -euo pipefail

phase="${1:-}"
repo_dir="${2:-}"
services=(
  kujo-email-https.service
  kujo-email-scheduler.service
  kujo-email-smtp-inbound.service
  kujo-email-smtp-submission.service
  kujo-email-webhook.service
)

if [[ -z "${phase}" || -z "${repo_dir}" || ! -d "${repo_dir}/deploy/systemd" ]]; then
  printf 'usage: systemd_live_guest.sh <setup|verify|restart|cleanup> <repo-dir>\n' >&2
  exit 2
fi

assert_services_active() {
  local service
  for service in "${services[@]}"; do
    test "$(systemctl is-active "${service}")" = "active"
    test "$(systemctl show -p User --value "${service}")" = "kujo-email"
    test "$(systemctl show -p Group --value "${service}")" = "kujo-email"
    test "$(systemctl show -p WorkingDirectory --value "${service}")" = "/usr/lib/kujo-email"
    [[ "$(systemctl show -p NRestarts --value "${service}")" =~ ^[0-9]+$ ]]
  done
  systemctl is-enabled kujo-email.target >/dev/null
  ss -H -ltn | awk '{print $4}' | grep -Eq '(^|:)2525$'
  ss -H -ltn | awk '{print $4}' | grep -Eq '(^|:)2587$'
  ss -H -ltn | awk '{print $4}' | grep -Eq '(^|:)8443$'
}

case "${phase}" in
  setup)
    test "$(uname -s)" = "Linux"
    test "$(systemctl is-system-running)" = "running"
    test -x /var/tmp/kujo-linux-target/debug/kujo
    command -v openssl >/dev/null
    command -v ss >/dev/null

    if [[ -e /usr/bin/kujo && ! -f /var/tmp/kujo-email-systemd-fixture-owned ]]; then
      printf 'refusing to replace a non-fixture /usr/bin/kujo\n' >&2
      exit 1
    fi

    sudo systemctl stop kujo-email.target >/dev/null 2>&1 || true
    sudo systemctl disable kujo-email.target >/dev/null 2>&1 || true
    sudo rm -rf /usr/lib/kujo-email /var/lib/kujo-email
    sudo touch /var/tmp/kujo-email-systemd-fixture-owned
    sudo install -D -m 0755 /var/tmp/kujo-linux-target/debug/kujo /usr/bin/kujo
    sudo install -D -m 0755 "${repo_dir}/bin/kujo-email" /usr/bin/kujo-email
    sudo install -D -m 0755 "${repo_dir}/deploy/systemd/kujo-email-drain" /usr/libexec/kujo-email/kujo-email-drain
    sudo install -D -m 0644 "${repo_dir}/deploy/systemd/kujo-email.sysusers" /usr/lib/sysusers.d/kujo-email.conf
    sudo systemd-sysusers /usr/lib/sysusers.d/kujo-email.conf
    sudo install -d -o root -g root -m 0755 /usr/lib/kujo-email
    sudo cp -a "${repo_dir}/src" /usr/lib/kujo-email/src
    sudo chown -R root:root /usr/lib/kujo-email/src
    sudo find /usr/lib/kujo-email/src -type d -exec chmod 0755 {} +
    sudo find /usr/lib/kujo-email/src -type f -exec chmod 0644 {} +
    sudo install -d -o kujo-email -g kujo-email -m 0700 /var/lib/kujo-email /var/lib/kujo-email/tls
    sudo install -d -o root -g kujo-email -m 0750 /etc/kujo-email
    sudo openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 2 \
      -subj /CN=localhost -addext subjectAltName=DNS:localhost,IP:127.0.0.1 \
      -keyout /var/lib/kujo-email/tls/private-key.pem \
      -out /var/lib/kujo-email/tls/certificate.pem >/dev/null 2>&1
    sudo chown kujo-email:kujo-email /var/lib/kujo-email/tls/private-key.pem /var/lib/kujo-email/tls/certificate.pem
    sudo chmod 0600 /var/lib/kujo-email/tls/private-key.pem
    sudo chmod 0644 /var/lib/kujo-email/tls/certificate.pem

    env_file="$(mktemp /var/tmp/kujo-email-env.XXXXXX)"
    printf '%s\n' \
      'KUJO_BIN=/usr/bin/kujo' \
      'KUJO_EMAIL_ENTRY_PATH=/usr/lib/kujo-email/src/main.kujo' \
      'KUJO_EMAIL_STATE_DIR=/var/lib/kujo-email' \
      'KUJO_EMAIL_SMTP_HOST=mail.example.com' \
      'KUJO_EMAIL_SMTP_INBOUND_HOST=127.0.0.1' \
      'KUJO_EMAIL_SMTP_INBOUND_PORT=2525' \
      'KUJO_EMAIL_SMTP_SUBMISSION_HOST=127.0.0.1' \
      'KUJO_EMAIL_SMTP_SUBMISSION_PORT=2587' \
      'KUJO_EMAIL_SMTP_MAX_CONCURRENCY=1' \
      'KUJO_EMAIL_SMTP_MAX_CONNECTIONS_PER_IP=8' \
      'KUJO_EMAIL_SMTP_MAX_CONNECTIONS_PER_MINUTE=60' \
      'KUJO_EMAIL_SMTP_MAX_SESSION_SECONDS=30' \
      'KUJO_EMAIL_HTTPS_HOST=127.0.0.1' \
      'KUJO_EMAIL_HTTPS_PORT=8443' \
      'KUJO_EMAIL_HTTPS_MAX_CONCURRENCY=1' \
      'KUJO_EMAIL_HTTPS_MAX_CONNECTIONS_PER_IP=8' \
      'KUJO_EMAIL_HTTPS_MAX_CONNECTIONS_PER_MINUTE=120' \
      'KUJO_EMAIL_HTTPS_MAX_SESSION_SECONDS=30' \
      'KUJO_EMAIL_MTA_STS_DOMAIN=example.com' \
      'KUJO_EMAIL_TLS_CERTIFICATE_PATH=/var/lib/kujo-email/tls/certificate.pem' \
      'KUJO_EMAIL_TLS_PRIVATE_KEY_PATH=/var/lib/kujo-email/tls/private-key.pem' \
      'KUJO_EMAIL_MALWARE_SCANNER=disabled' \
      'KUJO_EMAIL_CLAMD_HOST=127.0.0.1' \
      'KUJO_EMAIL_CLAMD_PORT=3310' \
      'KUJO_EMAIL_MALWARE_TIMEOUT_MS=1000' \
      'KUJO_EMAIL_SCHEDULER_NAME=outbound' \
      'KUJO_EMAIL_SCHEDULER_ROUTE_MODE=relay' \
      'KUJO_EMAIL_SCHEDULER_RELAY=fixture-relay' \
      'KUJO_EMAIL_SCHEDULER_MAX_CONCURRENCY=1' \
      'KUJO_EMAIL_SCHEDULER_MAX_RESTARTS=1' \
      'KUJO_EMAIL_SCHEDULER_POLL_INTERVAL_MS=250' \
      'KUJO_EMAIL_SCHEDULER_LEASE_SECONDS=30' \
      'KUJO_EMAIL_WEBHOOK_NAME=dispatcher' \
      'KUJO_EMAIL_WEBHOOK_MAX_CONCURRENCY=1' \
      'KUJO_EMAIL_WEBHOOK_POLL_INTERVAL_MS=250' \
      'KUJO_EMAIL_WEBHOOK_LEASE_SECONDS=30' \
      'KUJO_EMAIL_WEBHOOK_CHILD_TIMEOUT_MS=5000' \
      'KUJO_EMAIL_WEBHOOK_MAX_CONSECUTIVE_FAILURES=2' >"${env_file}"
    sudo install -o root -g kujo-email -m 0640 "${env_file}" /etc/kujo-email/email.env
    rm -f "${env_file}"

    if [[ ! -f /var/lib/kujo-email/email.db ]]; then
      sudo -u kujo-email env \
        KUJO_BIN=/usr/bin/kujo \
        KUJO_EMAIL_ENTRY_PATH=/usr/lib/kujo-email/src/main.kujo \
        KUJO_EMAIL_STATE_DIR=/var/lib/kujo-email \
        /usr/bin/kujo-email init example.com >/dev/null
    fi

    for service in "${services[@]}"; do
      sudo install -m 0644 "${repo_dir}/deploy/systemd/${service}" "/etc/systemd/system/${service}"
    done
    sudo install -m 0644 "${repo_dir}/deploy/systemd/kujo-email.target" /etc/systemd/system/kujo-email.target
    sudo systemd-analyze verify /etc/systemd/system/kujo-email.target \
      /etc/systemd/system/kujo-email-https.service \
      /etc/systemd/system/kujo-email-scheduler.service \
      /etc/systemd/system/kujo-email-smtp-inbound.service \
      /etc/systemd/system/kujo-email-smtp-submission.service \
      /etc/systemd/system/kujo-email-webhook.service
    sudo systemctl daemon-reload
    sudo systemctl enable --now kujo-email.target >/dev/null
    for _ in $(seq 1 60); do
      if assert_services_active >/dev/null 2>&1; then
        break
      fi
      sleep 1
    done
    assert_services_active
    printf 'setup=pass\n'
    ;;
  verify)
    assert_services_active
    printf 'verify=pass\n'
    ;;
  restart)
    assert_services_active
    before="$(systemctl show -p MainPID --value kujo-email-webhook.service)"
    [[ "${before}" =~ ^[1-9][0-9]*$ ]]
    sudo kill -KILL "${before}"
    after="${before}"
    for _ in $(seq 1 30); do
      sleep 1
      after="$(systemctl show -p MainPID --value kujo-email-webhook.service)"
      if [[ "${after}" =~ ^[1-9][0-9]*$ && "${after}" != "${before}" ]] && \
         [[ "$(systemctl is-active kujo-email-webhook.service)" = "active" ]]; then
        break
      fi
    done
    test "${after}" != "${before}"
    assert_services_active
    test "$(systemctl show -p NRestarts --value kujo-email-webhook.service)" -ge 1
    printf 'restart=pass\n'
    ;;
  cleanup)
    sudo systemctl disable --now kujo-email.target >/dev/null 2>&1 || true
    for service in "${services[@]}"; do
      sudo rm -f "/etc/systemd/system/${service}"
    done
    sudo rm -f /etc/systemd/system/kujo-email.target
    sudo rm -f /etc/kujo-email/email.env
    sudo rm -f /usr/lib/sysusers.d/kujo-email.conf
    sudo rm -f /usr/bin/kujo-email /usr/bin/kujo
    sudo rm -f /usr/libexec/kujo-email/kujo-email-drain
    sudo rm -rf /usr/lib/kujo-email
    sudo rm -rf /var/lib/kujo-email
    sudo rm -f /var/tmp/kujo-email-systemd-fixture-owned
    sudo systemctl daemon-reload
    printf 'cleanup=pass\n'
    ;;
  *)
    printf 'unknown phase: %s\n' "${phase}" >&2
    exit 2
    ;;
esac
