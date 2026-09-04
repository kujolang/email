# Provider sender requirements — observed 2026-08-31

This is versioned input to Doctor, not folklore. Refresh from primary provider sources before release.

| Provider | Current primary-source baseline | Kujo Email posture |
|---|---|---|
| Gmail personal | All senders: SPF or DKIM, valid forward/reverse DNS, TLS, RFC 5322, spam below 0.3%. About 5,000+/day per primary domain: SPF + DKIM + DMARC, alignment, one-click and visible unsubscribe for marketing/subscribed traffic. Google advises below 0.1% and never 0.3%. Enforcement increased from Nov 2025. | Stricter target: SPF + DKIM + DMARC/alignment for every production domain; marketing policy gate; readiness blocks DNS/TLS/DKIM. |
| Yahoo/AOL | All: SPF or DKIM, complaint below 0.3%, FCrDNS, RFC 5321/5322. Bulk: SPF + DKIM + DMARC pass/alignment, one-click and visible unsubscribe, honor within two days. | Same stricter baseline; destination group and reputation reason codes implemented. |
| Outlook.com consumer | High-volume domains above 5,000/day must satisfy SPF, DKIM and DMARC; noncompliant traffic receives 550 5.7.515. Microsoft recommends all three and valid PTR/reputation monitoring. | Treat all production domains as high-volume baseline; enhanced code normalization is incomplete. |
| Apple/iCloud | Explicit opt-in, immediate unsubscribe, ARC for forwarding, RFC 5321/5322, PTR, consistent but segmented IP/domain streams, SPF/DKIM/DMARC, bounce handling, no reactivation of suppressed users. | Consent and suppression fail closed; ARC and bounce pipeline incomplete. |

Sources: Google Email sender guidelines and FAQ (https://support.google.com/mail/answer/81126, https://support.google.com/mail/answer/14229414), Yahoo Sender Hub (https://senders.yahooinc.com/best-practices/), Microsoft high-volume announcement and authentication guidance (https://techcommunity.microsoft.com/blog/microsoftdefenderforoffice365blog/strengthening-email-ecosystem-outlook%E2%80%99s-new-requirements-for-high%E2%80%90volume-senders/4399730, https://learn.microsoft.com/en-us/defender-office-365/email-authentication-about), Apple iCloud Postmaster (https://support.apple.com/en-us/102322).

## Provider feedback implementation status

Google Postmaster Tools traffic statistics are implemented through Google's
current v2 `domains.domainStats.query` API as an optional, bounded,
credential-isolated Reputation Guard input. The adapter requests daily spam,
SPF, DKIM, DMARC, inbound-TLS, reject and temporary-failure rates and applies a
versioned Kujo classification; v2 does not expose the former v1 domain/IP
reputation categories. The adapter records source freshness, preserves raw
evidence privately, and cannot relax local policy. Yahoo CFL and Microsoft
JMRP now feed the canonical ARF complaint, suppression, and Reputation Guard
path through explicit reporter policies. Yahoo uses its published exact
envelope sender and DKIM domain. Microsoft does not publish a stable reporter
identity in the cited public material, so JMRP requires operator-pinned
enrolled envelope, From, DKIM, recipient, and sending-domain identities.
Microsoft SNDS operator-normalized observations are bounded and can tighten
Microsoft-scoped scheduling. Its generated automated-access URL is isolated in
an owner-only file and restricted to the current exact portal origin; unknown
live formats fail closed rather than being guessed. These are fixture-proven
local contracts, not live enrollment evidence. See
`docs/PROVIDER_FEEDBACK_2026-09-04.md`.

Primary API sources: https://developers.google.com/workspace/gmail/postmaster/reference/rest/v2/domains.domainStats/query and https://developers.google.com/workspace/gmail/postmaster/guides/migration-v2 (observed 2026-09-02).
