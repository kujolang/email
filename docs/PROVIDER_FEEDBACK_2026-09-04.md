# Provider feedback contracts — observed 2026-09-04

This dated artifact records only current primary-source facts and the exact
local contract built from them. Provider enrollment and dashboards are
external observations; they are never inferred from a provider-looking From
header or an LLM classification.

## Yahoo Complaint Feedback Loop

Yahoo documents CFL as a domain-based service for DKIM-signed mail. An
enrolled DKIM domain receives RFC 5965 ARF complaints at its enrolled address.
Yahoo also publishes the report identity: SMTP MAIL FROM
`feedback@arf.mail.yahoo.com` and a passing DKIM signature with
`d=arf.mail.yahoo.com`. The adapter therefore requires both exact identities,
the configured tenant-owned report recipient, the configured sending domain
inside the ARF report, and the existing bounded ARF/MIME/message-recipient
binding before suppression or reputation mutation. Yahoo and AOL-hosted
complaints use the same integration.

Primary sources:

- https://senders.yahooinc.com/complaint-feedback-loop/
- https://senders.yahooinc.com/faqs/
- https://www.rfc-editor.org/rfc/rfc5965
- https://www.rfc-editor.org/rfc/rfc6650

## Microsoft JMRP

Microsoft documents JMRP as an SNDS-enrolled service that returns the full
message and headers for Outlook.com mail marked junk or phishing. Its public
Postmaster material does not publish a stable SMTP envelope sender, From
domain, or DKIM signing domain for reports. Kujo Email does not guess those
security identities. The operator must pin all three from the enrolled route,
and ingestion requires the exact configured recipient plus passing DKIM from
the pinned domain. Changing a pin is an explicit plan/apply operation.

Primary sources:

- https://substrate.office.com/ip-domain-management-snds/Postmaster/Services
- https://substrate.office.com/ip-domain-management-snds/snds
- https://support.microsoft.com/en-us/outlook/sender-support-in-outlook-com

## Microsoft SNDS

The current portal states that it exposes IP reputation and complaint health,
requires proof of responsibility for IP space, and replaced the legacy portal.
It also states that old automated access URLs were deprecated on 2026-06-22
and that trap-hit counts were removed on 2026-07-22. The Automated Data Access
page requires an enrolled Microsoft account and its public page does not expose
a versioned response schema.

The v1 adapter therefore has two deliberately separate boundaries:

1. An owner-only mode-0600 credential file contains the complete generated
   access URL. Only exact HTTPS URLs under
   `substrate.office.com/ip-domain-management-snds/` are accepted. Requests
   pin DNS, deny private destinations, refuse redirects, use a 30-second
   timeout, and cap the response at 2 MiB. The URL never appears in normal
   output or receipts.
2. A deterministic `microsoft-snds-operator-export.v1` JSON contract accepts
   at most 366 dated per-IP observations, validates counts and identities,
   records body-free normalized evidence, and may only tighten the
   Microsoft-scoped Reputation Guard. Unsupported live response formats fail
   with `MICROSOFT_SNDS_RESPONSE_FORMAT_UNSUPPORTED`; core SMTP continues.

This is local adapter and acquisition-boundary evidence, not proof of live
SNDS enrollment or of a stable public Microsoft wire schema. A captured,
redacted enrolled response is required before adding another decoder or making
a live-interoperability claim.

Primary source:

- https://substrate.office.com/ip-domain-management-snds/snds

## Triple Win

- Operator/developer: exact trust configuration, plan/apply changes, and
  fail-closed reason codes replace fragile mailbox rules.
- Agent/automation: versioned schemas and body-free evidence make provider
  feedback deterministic and safely queryable.
- Mail ecosystem/recipient: authenticated complaints suppress the bound
  recipient immediately and provider degradation reduces sending pressure,
  while spoofed reports cannot poison suppression or reputation.
