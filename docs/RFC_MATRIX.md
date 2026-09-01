# Standards compliance matrix

Status is evidence-bounded as of 2026-08-31. `partial` means only the listed behavior exists.

| Standard | Requirement | Status | Evidence / limitation |
|---|---|---|---|
| RFC 5321 SMTP | required | partial | versioned state, actual loopback STARTTLS inbound listener, independent client interoperability/open-relay rejection, MAIL SIZE/BODY, command/recipient/DATA bounds, private raw evidence, bounded reply parser and outbound client; DATA remains bounded in memory and public concurrent worker is blocked |
| RFC 5322 Internet Message Format | required | partial | deterministic serializer plus bounded header parser with unfolding, syntax/size/count limits and duplicate security-header rejection; full address/date/encoded-word semantics incomplete |
| RFC 2045–2049 MIME | required | partial | bounded multipart metadata parser with strict boundaries, depth/part/attachment limits, transfer-encoding allowlist, safe filenames and body-free hashes; streaming, decoding, charset and full parameter semantics incomplete |
| RFC 6409 submission | required | partial | real fixture-gated STARTTLS listener, post-upgrade EHLO reset, scoped authentication, tenant sender authorization, suppression-first transactional queueing; public concurrent service, port profiles and full submission shapes incomplete |
| RFC 4954 SMTP AUTH | required | partial | interoperable PLAIN/LOGIN over established TLS with strict base64/UTF-8 decode, revocation/expiry/scope checks and bounded failure attempts; SASLprep/channel binding and public service incomplete |
| RFC 3461/3463 DSN/enhanced codes | required | partial | bounded per-message/per-recipient field parser, required singleton fields, enhanced-code validation and deterministic bounce/suppression classification; MIME extraction, origin authentication and ingestion transaction incomplete |
| RFC 3207 / RFC 8314 TLS | required | partial | verified TLS/STARTTLS client and loopback inbound server handshakes, TLS 1.2+ acceptor and per-stream timeouts pass independent interoperability; production certificate reload/public listener/submission profiles incomplete |
| RFC 7208 SPF | required | partial | deterministic singleton/version/mechanism/domain/IP/CIDR/terminator checks, direct DNS-lookup budget and explicit unresolved-recursion state; macro expansion, recursive DNS evaluation and live authorization proof incomplete |
| RFC 6376 + RFC 8301 DKIM | required | partial | relaxed header/body canonicalization, RSA-SHA256 signing, From coverage, empty-body vector, exact DNS key matching, fail-closed selector lifecycle, signed SMTP wire, internal verification and independent OpenSSL verification pass; inbound parsing/DNS verification and live lifecycle proof incomplete |
| RFC 7489 DMARC | required | partial | deterministic singleton/tag/policy/alignment-mode validation plus strict/relaxed DKIM/SPF alignment evaluation using an explicit organizational-domain input; bounded entity/DTD-denying aggregate XML normalization, safe gzip/exact-single-file ZIP extraction and tenant-bound persistence implemented; Public Suffix List derivation and discovery incomplete |
| RFC 8617 ARC | optional | deferred | not implemented |
| RFC 8461 MTA-STS | required | partial | deterministic DNS policy id and exact policy wire generation plus Host-bound loopback HTTP service, cache/content-type headers and independent curl checks; public HTTPS/certificate deployment and policy rotation operations incomplete |
| RFC 8460 TLS-RPT | required | partial | desired DNS plus bounded JSON normalization, tenant-domain binding, immutable summary/failure persistence, private raw evidence and idempotent fixture ingestion; authenticated public endpoint and operational feedback loop incomplete |
| RFC 8058 one-click unsubscribe | required for marketing/subscription | partial | automatic signed HTTPS capability URL, both required headers plus a human-readable body URL on independently observed signed SMTP wire, exact bounded form POST, immediate idempotent suppression and immutable events; public HTTPS deployment and managed signing-key rotation incomplete |
| RFC 7672 DANE SMTP | optional | partial/deferred | DNSSEC-aware TLSA lookup exists; SMTP DANE verification/lifecycle remains deferred |
| RFC 6531 SMTPUTF8 | optional | deferred | ASCII-only support is not yet enforced |
| RFC 5965 ARF | required feedback input | partial | bounded feedback-field parser normalizes abuse/fraud/virus/other reports, validates source IP, hashes recipient identity and emits suppression action/evidence reference; MIME extraction and origin authentication incomplete |

Primary specifications: https://www.rfc-editor.org/rfc/rfc5321, https://www.rfc-editor.org/rfc/rfc5322, https://www.rfc-editor.org/rfc/rfc6376, https://www.rfc-editor.org/rfc/rfc7208, https://www.rfc-editor.org/rfc/rfc7489, https://www.rfc-editor.org/rfc/rfc8058, https://www.rfc-editor.org/rfc/rfc8461, https://www.rfc-editor.org/rfc/rfc8460.
