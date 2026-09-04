#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
fixture="${fixture_dir}/spf.json"
printf '%s\n' '{"example.com":{"TXT":["v=spf1 include:%{d2r}.net -all exp=explain.example.com"]},"com.example.net":{"TXT":["v=spf1 ip4:192.0.2.0/24 -all"]},"explain.example.com":{"TXT":["Denied %{c} for %{s} at %{r}"]}}' >"${fixture}"

denied="$(${repo_dir}/bin/kujo-email auth spf-evaluate --domain example.com --client-ip 192.0.2.4 --source "${fixture}")"
rg -q 'EMAIL_DNS_FIXTURE_DENIED' <<<"${denied}"

first="$(KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 ${repo_dir}/bin/kujo-email auth spf-evaluate --domain example.com --client-ip 192.0.2.4 --sender sender@example.com --helo client.example.net --receiver mx.example.com --now-epoch 12345 --source "${fixture}")"
second="$(KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 ${repo_dir}/bin/kujo-email auth spf-evaluate --domain example.com --client-ip 192.0.2.4 --sender sender@example.com --helo client.example.net --receiver mx.example.com --now-epoch 12345 --source "${fixture}")"
test "${first}" = "${second}"
rg -q '"result": "pass"' <<<"${first}"
rg -q '"dns_lookups": 1' <<<"${first}"
rg -q 'evidence:spf:' <<<"${first}"
if rg -q 'access_token|private_key|password' <<<"${first}"; then exit 1; fi

fail="$(KUJO_EMAIL_ALLOW_DNS_FIXTURE=1 ${repo_dir}/bin/kujo-email auth spf-evaluate --domain example.com --client-ip 203.0.113.4 --sender sender@example.com --helo client.example.net --receiver mx.example.com --now-epoch 12345 --source "${fixture}")"
rg -q '"result": "fail"' <<<"${fail}"
rg -q '"explanation": "Denied 203.0.113.4 for sender@example.com at mx.example.com"' <<<"${fail}"
rg -q '"explanation_source": "publisher"' <<<"${fail}"

echo "SPF evaluation integration tests: 11 passed"
