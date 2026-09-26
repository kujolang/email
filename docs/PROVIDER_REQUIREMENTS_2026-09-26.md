# Provider requirements refresh — 2026-09-26

This dated documentation check supplements the [September 6 review](PROVIDER_REQUIREMENTS_2026-09-06.md).
It does not prove enrollment, authentication, inbox placement or capacity.

| Primary source | Observed requirement | Certification consequence |
| --- | --- | --- |
| [Google sender guidelines](https://support.google.com/mail/answer/81126) | All senders need SPF or DKIM, valid forward/reverse DNS, TLS and spam rates below 0.3%. Bulk senders need SPF, DKIM and DMARC; direct mail needs alignment. Marketing/subscription bulk mail needs one-click unsubscribe and a visible body link. | Retain the existing authentication, DNS, unsubscribe and reputation gates. The page uses both “more than 5,000” prose and a “5,000 or more” heading; do not derive a policy relaxation from that wording. |
| [Microsoft 550 5.7.515 support guidance](https://support.microsoft.com/en-us/outlook/fix-ndr-error-550-5-7-515-in-outlook-com) | High-volume classification uses 5,000 or more messages to Microsoft consumer services with the same From domain. SPF and DKIM must both pass, with a published DMARC policy and alignment through at least one. | Preserve the September 6 correction to the older threshold wording and require live deployment evidence. |
| [Yahoo Sender Hub](https://senders.yahooinc.com/best-practices/) | The official page remains indexed, but direct retrieval again returned HTTP 429. | Direct-page refresh remains incomplete. Do not label indexed text a successful live fetch or infer changed requirements. |

Google and Microsoft pages were readable through the research browser on this
date. Yahoo's failed retrieval is retained as a limitation. No provider API
format, account eligibility, enrollment or future policy stability is certified.
No production policy or sending threshold was changed from this review.
