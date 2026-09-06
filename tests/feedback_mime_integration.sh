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
dsn_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to missing@example.net --kind transactional --subject Receipt --text body --idempotency-key mime-dsn)"
dsn_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${dsn_out}")"
arf_out="$("${repo_dir}/bin/kujo-email" send --from billing@example.com --to customer@example.net --kind transactional --subject Alert --text body --idempotency-key mime-arf)"
arf_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["message_id"])' <<<"${arf_out}")"

python3 - "${fixture_dir}" "${KUJO_EMAIL_STATE_DIR}/email.db" "${dsn_id}" "${arf_id}" <<'PY'
import hashlib, json, pathlib, sqlite3, sys
root = pathlib.Path(sys.argv[1]); db_path = sys.argv[2]; dsn_id, arf_id = sys.argv[3:5]
dsn = ("Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: Mailer Daemon <postmaster@mx.remote.test>\r\nTo: bounce@example.com\r\nSubject: Delivery status\r\nMIME-Version: 1.0\r\nContent-Type: multipart/report; report-type=delivery-status; boundary=dsn-boundary\r\n\r\n--dsn-boundary\r\nContent-Type: text/plain\r\n\r\nDelivery failed.\r\n--dsn-boundary\r\nContent-Type: message/delivery-status\r\n\r\n" + f"Reporting-MTA: dns; mx.remote.test\r\nOriginal-Envelope-Id: {dsn_id}\r\n\r\n" + "Final-Recipient: rfc822; missing@example.net\r\nAction: failed\r\nStatus: 5.1.1\r\n--dsn-boundary--\r\n")
arf = ("Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: Abuse Desk <abuse@fbl.provider.test>\r\nTo: abuse@example.com\r\nSubject: Feedback report\r\nMIME-Version: 1.0\r\nContent-Type: multipart/report; report-type=feedback-report; boundary=arf-boundary\r\n\r\n--arf-boundary\r\nContent-Type: text/plain\r\n\r\nComplaint.\r\n--arf-boundary\r\nContent-Type: message/feedback-report\r\n\r\nFeedback-Type: abuse\r\nUser-Agent: Provider FBL\r\nVersion: 1\r\n" + f"Original-Rcpt-To: rfc822; customer@example.net\r\nOriginal-Message-ID: {arf_id}\r\n" + "Source-IP: 192.0.2.10\r\nReported-Domain: example.com\r\n--arf-boundary\r\nContent-Type: text/rfc822-headers\r\n\r\n" + f"From: billing@example.com\r\nTo: customer@example.net\r\nMessage-ID: {arf_id}\r\n" + "--arf-boundary--\r\n")
dmarc_failure = ("Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: DMARC Reporter <reports@fbl.provider.test>\r\nTo: dmarc@example.com\r\nSubject: Authentication failure\r\nMIME-Version: 1.0\r\nContent-Type: multipart/report; report-type=feedback-report; boundary=failure-boundary\r\n\r\n--failure-boundary\r\nContent-Type: text/plain\r\n\r\nAuthentication failure.\r\n--failure-boundary\r\nContent-Type: message/feedback-report\r\n\r\nFeedback-Type: auth-failure\r\nVersion: 1\r\nUser-Agent: DMARC Reporter\r\nAuth-Failure: dmarc\r\nIdentity-Alignment: none\r\nDelivery-Result: delivered\r\nOriginal-Mail-From: sender@example.net\r\nSource-IP: 192.0.2.2\r\nReported-Domain: example.com\r\n--failure-boundary\r\nContent-Type: text/rfc822-headers\r\n\r\nFrom: sender@example.com\r\nTo: recipient@example.net\r\n--failure-boundary--\r\n")
auth = json.dumps({"schema":"dev.kujolang.email.inbound-authentication.v1","dmarc_evaluated":True,"dmarc":{"result":"pass"},"dkim_evaluated":False,"dkim":None,"spf_evaluated":False,"spf":None}, sort_keys=True, separators=(",", ":"))
conn = sqlite3.connect(db_path)
for inbound_id, mail_from, raw in (("inbound-dsn", "", dsn), ("inbound-arf", "reports@fbl.provider.test", arf), ("inbound-dmarc-failure", "reports@fbl.provider.test", dmarc_failure), ("inbound-unauth", "reports@fbl.provider.test", arf)):
    path = root / f"{inbound_id}.eml"; data = raw.encode(); path.write_bytes(data); path.chmod(0o600)
    row_auth = auth if inbound_id != "inbound-unauth" else json.dumps({"dmarc_evaluated":False,"dkim_evaluated":False,"spf_evaluated":False}, separators=(",", ":"))
    conn.execute("INSERT INTO inbound_messages (id,tenant_id,mail_from,recipients_json,peer_address,message_sha256,message_size,raw_path,mime_json,authentication_json,state,received_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", (inbound_id,"default",mail_from,'["feedback@example.com"]',"192.0.2.20:25",hashlib.sha256(data).hexdigest(),len(data),str(path),"{}",row_auth,"RECEIVED","2026-09-04T00:00:00Z"))
conn.commit()
PY

dsn_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound inbound-dsn --type dsn)"
[[ "${dsn_result}" == *FEEDBACK_ORIGIN_AUTHENTICATED* ]]
[[ "${dsn_result}" == *'"dmarc"'* ]]
[[ "${dsn_result}" == *EMAIL_BOUNCE_HARD_ADDRESS* ]]
[[ "${dsn_result}" == *'"source_inbound_message_id": "inbound-dsn"'* ]]

arf_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound inbound-arf --type arf)"
[[ "${arf_result}" == *FEEDBACK_ORIGIN_AUTHENTICATED* ]]
[[ "${arf_result}" == *'"recipient_address_included": false'* ]]
[[ "${arf_result}" != *customer@example.net* ]]

dmarc_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound inbound-dmarc-failure --type dmarc-failure)"
python3 -c 'import json,sys; result=json.load(sys.stdin); data=result["data"]; report=data["failure_report"]; assert result["ok"] is True and data["inserted"] == 1 and data["idempotent_replay"] is False and data["suppression_action"] == "none" and report["rfc"] == 9991 and report["auth_failure"] == "dmarc" and report["reported_domain"] == "example.com"' <<<"${dmarc_result}"
[[ "${dmarc_result}" == *FEEDBACK_ORIGIN_AUTHENTICATED* ]]
[[ "${dmarc_result}" == *'"source_inbound_message_id": "inbound-dmarc-failure"'* ]]

unauth_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound inbound-unauth --type arf)"
[[ "${unauth_result}" == *FEEDBACK_ORIGIN_AUTHENTICATION_REQUIRED* ]]
cross_tenant_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound inbound-arf --tenant tenant-b --type arf)"
[[ "${cross_tenant_result}" == *EMAIL_INBOUND_MESSAGE_UNKNOWN* ]]
replay_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound inbound-dsn --type dsn)"
[[ "${replay_result}" == *'"idempotent_replay": true'* ]]
state_facts="$(sqlite3 -separator '|' "${KUJO_EMAIL_STATE_DIR}/email.db" "SELECT (SELECT COUNT(*) FROM dmarc_failure_reports),(SELECT COUNT(*) FROM complaints),(SELECT COUNT(*) FROM bounces),(SELECT COUNT(*) FROM suppressions),(SELECT state FROM messages WHERE id='${dsn_id}'),(SELECT state FROM messages WHERE id='${arf_id}');")"
[[ "${state_facts}" == "1|1|1|2|BOUNCED|SUPPRESSED" ]]

chmod 0644 "${fixture_dir}/inbound-dsn.eml"
unsafe_result="$("${repo_dir}/bin/kujo-email" feedback ingest-inbound inbound-dsn --type dsn)"
[[ "${unsafe_result}" == *EMAIL_FEEDBACK_INBOUND_SOURCE_UNSAFE* ]]

printf 'authenticated DSN/ARF MIME ingestion tests: 23 passed\n'
