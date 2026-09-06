# Provider requirements follow-up — 2026-09-06

This supplements the [2026-08-31 matrix](PROVIDER_REQUIREMENTS_2026-08-31.md).
It records documentation checks, not enrollment or live deliverability evidence.

| Source | Checked requirement | Local implication |
|---|---|---|
| [Google sender guidelines](https://support.google.com/mail/answer/81126) | Bulk sender authentication/alignment, TLS, forward/reverse DNS, complaint-rate controls and one-click unsubscribe remain certification inputs. | Retain the stricter production policy and public-evidence gates. |
| [Microsoft error 550 5.7.515 guidance](https://support.microsoft.com/en-us/outlook/fix-ndr-error-550-5-7-515-in-outlook-com) | The support page defines high volume as **5,000 or more** messages using the same From domain; SPF and DKIM must both pass, with DMARC and alignment. | This corrects the older matrix's “above 5,000” wording. Email already applies its stricter policy to all production domains. |
| [Yahoo Sender Hub](https://senders.yahooinc.com/best-practices/?is_listing=false) | Indexed official text retains SPF+DKIM+DMARC for bulk, complaint rate below 0.3%, forward/reverse DNS and unsubscribe handling within two days. | No policy relaxation. Retrieval returned cached indexed text; direct fetch returned HTTP 429, so a live-page refresh remains an operator check. |

The Microsoft announcement page did not yield readable content, so the current
Microsoft Support article above supplies the authentication requirement.
No comprehensive certification of provider API response formats, enrollment
eligibility or future policy stability is claimed. Recheck primary documents
when selecting and certifying the production sender.
