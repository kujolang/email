#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT

export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/debug/kujo}"
export KUJO_EMAIL_STATE_DIR="${fixture_dir}/state"
export KUJO_EMAIL_NOW="2026-09-04T00:00:00Z"
export KUJO_EMAIL_NOW_EPOCH="1788470400"

"${repo_dir}/bin/kujo-email" init example.com >/dev/null
yahoo_message="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to yahoo-user@yahoo.com --kind transactional --subject Yahoo --text body --idempotency-key yahoo-cfl-message)"
yahoo_message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${yahoo_message}")"
microsoft_message="$("${repo_dir}/bin/kujo-email" send --from sender@example.com --to microsoft-user@outlook.com --kind transactional --subject Microsoft --text body --idempotency-key microsoft-jmrp-message)"
microsoft_message_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${microsoft_message}")"

yahoo_plan_a="$("${repo_dir}/bin/kujo-email" provider reporter-add --provider yahoo-cfl --domain example.com --report-recipient yahoo-feedback@example.com)"
yahoo_plan_b="$("${repo_dir}/bin/kujo-email" provider reporter-add --provider yahoo-cfl --domain example.com --report-recipient yahoo-feedback@example.com)"
test "${yahoo_plan_a}" = "${yahoo_plan_b}"
rg -q 'PROVIDER_REPORTER_POLICY_PLANNED' <<<"${yahoo_plan_a}"
rg -q 'feedback@arf.mail.yahoo.com' <<<"${yahoo_plan_a}"
"${repo_dir}/bin/kujo-email" provider reporter-add --provider yahoo-cfl --domain example.com --report-recipient yahoo-feedback@example.com --apply >/dev/null
yahoo_replay="$("${repo_dir}/bin/kujo-email" provider reporter-add --provider yahoo-cfl --domain example.com --report-recipient yahoo-feedback@example.com --apply)"
rg -q '"idempotent_replay": true' <<<"${yahoo_replay}"

missing_pins="$("${repo_dir}/bin/kujo-email" provider reporter-add --provider microsoft-jmrp --domain example.com --report-recipient microsoft-feedback@example.com)"
rg -q 'MICROSOFT_JMRP_OPERATOR_PINS_REQUIRED' <<<"${missing_pins}"
"${repo_dir}/bin/kujo-email" provider reporter-add --provider microsoft-jmrp --domain example.com --report-recipient microsoft-feedback@example.com --envelope-sender reports@jmrp.enrolled.test --from-domain jmrp.enrolled.test --dkim-domain jmrp.enrolled.test --apply >/dev/null

reporter_list="$("${repo_dir}/bin/kujo-email" provider reporter-list)"
rg -q '"provider": "yahoo-cfl"' <<<"${reporter_list}"
rg -q '"provider": "microsoft-jmrp"' <<<"${reporter_list}"
rg -q 'operator-pinned-enrolled-origin' <<<"${reporter_list}"

python3 - "${fixture_dir}" "${KUJO_EMAIL_STATE_DIR}/email.db" "${yahoo_message_id}" "${microsoft_message_id}" <<'PY'
import hashlib, json, pathlib, sqlite3, sys
root = pathlib.Path(sys.argv[1]); db_path = sys.argv[2]; yahoo_id, microsoft_id = sys.argv[3:5]

def report(from_addr, recipient, message_id, original_recipient, user_agent):
    boundary = "provider-boundary"
    return (
        "Date: Fri, 21 Nov 1997 09:55:06 -0600\r\n"
        f"From: Feedback Reporter <{from_addr}>\r\n"
        f"To: {recipient}\r\nSubject: Complaint report\r\nMIME-Version: 1.0\r\n"
        f"Content-Type: multipart/report; report-type=feedback-report; boundary={boundary}\r\n\r\n"
        f"--{boundary}\r\nContent-Type: text/plain\r\n\r\nComplaint.\r\n"
        f"--{boundary}\r\nContent-Type: message/feedback-report\r\n\r\n"
        f"Feedback-Type: abuse\r\nUser-Agent: {user_agent}\r\nVersion: 1\r\n"
        f"Original-Rcpt-To: rfc822; {original_recipient}\r\nOriginal-Message-ID: {message_id}\r\n"
        "Source-IP: 192.0.2.10\r\nReported-Domain: example.com\r\n"
        f"--{boundary}\r\nContent-Type: text/rfc822-headers\r\n\r\n"
        f"From: sender@example.com\r\nTo: {original_recipient}\r\nMessage-ID: {message_id}\r\n"
        f"--{boundary}--\r\n"
    )

def auth(domain):
    return json.dumps({"schema":"dev.kujolang.email.inbound-authentication.v1","dmarc_evaluated":False,"dmarc":None,"dkim_evaluated":True,"dkim":{"result":"pass","signatures":[{"result":"pass","domain":domain}]},"spf_evaluated":False,"spf":None}, sort_keys=True, separators=(",", ":"))

rows = [
    ("provider-yahoo-valid", "feedback@arf.mail.yahoo.com", "yahoo-feedback@example.com", report("feedback@arf.mail.yahoo.com", "yahoo-feedback@example.com", yahoo_id, "yahoo-user@yahoo.com", "Yahoo! Mail AntiSpam Feedback"), auth("arf.mail.yahoo.com")),
    ("provider-yahoo-spoof", "feedback@attacker.test", "yahoo-feedback@example.com", report("feedback@arf.mail.yahoo.com", "yahoo-feedback@example.com", yahoo_id, "yahoo-user@yahoo.com", "Yahoo! Mail AntiSpam Feedback"), auth("arf.mail.yahoo.com")),
    ("provider-microsoft-valid", "reports@jmrp.enrolled.test", "microsoft-feedback@example.com", report("reports@jmrp.enrolled.test", "microsoft-feedback@example.com", microsoft_id, "microsoft-user@outlook.com", "Microsoft JMRP"), auth("jmrp.enrolled.test")),
    ("provider-microsoft-spoof", "reports@jmrp.enrolled.test", "microsoft-feedback@example.com", report("reports@jmrp.enrolled.test", "microsoft-feedback@example.com", microsoft_id, "microsoft-user@outlook.com", "Microsoft JMRP"), auth("attacker.test")),
]
conn = sqlite3.connect(db_path)
for inbound_id, mail_from, recipient, raw, authentication in rows:
    path = root / f"{inbound_id}.eml"; data = raw.encode("utf-8"); path.write_bytes(data); path.chmod(0o600)
    conn.execute("INSERT INTO inbound_messages (id,tenant_id,mail_from,recipients_json,peer_address,message_sha256,message_size,raw_path,mime_json,authentication_json,state,received_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", (inbound_id,"default",mail_from,json.dumps([recipient],separators=(",", ":")),"192.0.2.20:25",hashlib.sha256(data).hexdigest(),len(data),str(path),"{}",authentication,"RECEIVED","2026-09-04T00:00:00Z"))
conn.commit()
PY

yahoo_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound provider-yahoo-valid --type arf --provider yahoo-cfl --domain example.com)"
rg -q 'PROVIDER_REPORT_ORIGIN_AUTHENTICATED' <<<"${yahoo_result}"
rg -q '"provider": "yahoo-cfl"' <<<"${yahoo_result}"
rg -q '"suppressed": 1' <<<"${yahoo_result}"
if rg -q 'yahoo-user@yahoo.com' <<<"${yahoo_result}"; then exit 1; fi

yahoo_spoof="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound provider-yahoo-spoof --type arf --provider yahoo-cfl --domain example.com)"
rg -q 'PROVIDER_REPORT_ENVELOPE_SENDER_MISMATCH' <<<"${yahoo_spoof}"

microsoft_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound provider-microsoft-valid --type arf --provider microsoft-jmrp --domain example.com)"
rg -q 'PROVIDER_REPORT_ORIGIN_AUTHENTICATED' <<<"${microsoft_result}"
rg -q '"provider": "microsoft-jmrp"' <<<"${microsoft_result}"
rg -q '"suppressed": 1' <<<"${microsoft_result}"
if rg -q 'microsoft-user@outlook.com' <<<"${microsoft_result}"; then exit 1; fi

microsoft_spoof="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound provider-microsoft-spoof --type arf --provider microsoft-jmrp --domain example.com)"
rg -q 'PROVIDER_REPORT_DKIM_REQUIRED' <<<"${microsoft_spoof}"

missing_policy="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound provider-yahoo-valid --type arf --provider yahoo-cfl --domain absent.example)"
rg -q 'PROVIDER_REPORTER_POLICY_REQUIRED' <<<"${missing_policy}"
cross_tenant="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound provider-yahoo-valid --tenant other --type arf --provider yahoo-cfl --domain example.com)"
rg -q 'EMAIL_INBOUND_MESSAGE_UNKNOWN' <<<"${cross_tenant}"

facts="$(sqlite3 -separator '|' "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT (SELECT provider FROM complaints WHERE message_id='${yahoo_message_id}'),(SELECT provider FROM complaints WHERE message_id='${microsoft_message_id}'),(SELECT reason FROM suppressions WHERE recipient='yahoo-user@yahoo.com'),(SELECT reason FROM suppressions WHERE recipient='microsoft-user@outlook.com'),(SELECT COUNT(*) FROM reputation_signals WHERE signal_type='complaints');")"
test "${facts}" = "yahoo-cfl|microsoft-jmrp|complaint|complaint|2"

printf 'provider reporter integration tests: 29 passed\n'
