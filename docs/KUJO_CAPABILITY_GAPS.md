# Kujo capability-gap report

Verified against the current local `kujolang/kujo` source, tests and standard-library inventory on 2026-08-31.

| Capability | Evidence | Classification | Disposition |
|---|---|---|---|
| Raw TCP listen/accept/connect/send/receive plus peer metadata/timeouts | `src/interpreter/native_functions/network.rs`; Kujo commit `bd1fdd0` | available generic primitive | `tcp_info` and 1–600000 ms `tcp_set_timeouts` are integrated into the bounded inbound SMTP fixture listener |
| Programmable HTTP server/routes | `http_server`, `http_listen`, route tests; Kujo commit `7e3cd9d` | available generic primitive | usable; inbound request bodies are capped at 8 MiB before route dispatch; streaming and concurrent production serving remain application gaps |
| Static HTTPS server | `src/serve_http.rs` accepts cert/key | available CLI mechanism | not a TLS socket API |
| TLS client/server socket and STARTTLS upgrade | `tls_connect`, `tls_acceptor`, `tls_upgrade_client`, `tls_upgrade_server`, `tls_send`, `tls_receive`; Kujo commit `32df023` | available generic primitive | integrated into outbound fixture delivery, host readiness and the inbound fixture listener; production listener/submission profiles remain |
| Certificate inspection/SNI/hostname verification | `tls_info` and mandatory verification in `src/interpreter/native_functions/tls.rs`; round-trip test | available generic primitive | SHA-256 fingerprints and negotiated protocol/cipher exposed without key material |
| DNS MX/TXT/PTR/TLSA lookup | `dns_lookup_*`; Kujo commit `5d9fdc2` | available generic primitive | integrated into Email DNS verification with bounded deterministic envelopes |
| DNSSEC validation awareness | per-record proof plus envelope status in `kujo.dns.lookup.v1` | available generic primitive | DANE callers must fail closed unless status is `SECURE` |
| SQLite/WAL and transactions | unified `db_*` builtins and examples | available generic primitive | used by local queue foundation |
| RSA/HMAC/SHA and private-file write | standard library and crypto tests | available generic primitives | DKIM relaxed canonicalization and RSA-SHA256 signing implemented in Email; lifecycle/DNS/wire integration remains |
| Precise per-socket timeout configuration | `tcp_set_timeouts` and `tcp_info`; Kujo commit `bd1fdd0` | available generic primitive | bounded per-connection read/write policy survives STARTTLS; destination scheduler policy remains Email work |
| Strict base64-to-UTF-8 decode without filesystem or lossy conversion | `decode_base64_utf8`; Kujo commit `d7c7db2` | available generic primitive | used by SMTP AUTH PLAIN/LOGIN credential exchange; malformed base64 and invalid UTF-8 fail deterministically |
| Per-request HTTP SSRF controls and response ceiling | `http_request` destination policy, DNS pinning, redirect denial and `max_response_bytes`; Kujo commits `64b3342` and `768e09d` | available generic primitive | Email production webhooks force private/link-local denial that cannot be relaxed globally, pin validated DNS answers, refuse redirects and cap responses at 64 KiB; loopback is an explicit fixture-only profile |
| Source-bound TCP client connections | `tcp_connect_bound`; Kujo commit `d8882b2` | available generic primitive | validates a unicast source-IP literal, binds before connect and preserves capability/destination policy; Email's signed SMTP fixture now proves the selected tenant IP-pool address is the actual socket source |

No generic gap has been hidden behind a large Rust Email implementation. Reusable DNS, TLS, TCP metadata/timeouts/source binding, strict base64/UTF-8 decoding, bounded inbound HTTP handling and SSRF-safe callback controls were added to Kujo core and pushed before Email integration. Production SMTP remains incomplete because Email's public concurrent listeners/scheduler, inbound authentication/content pipeline and remaining delivery controls are not yet complete, not because protocol work was replaced by an external MTA.
