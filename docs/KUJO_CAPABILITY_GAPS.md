# Kujo capability-gap report

Verified against the current local `kujolang/kujo` source, tests and standard-library inventory on 2026-08-31.

| Capability | Evidence | Classification | Disposition |
|---|---|---|---|
| Raw TCP listen/accept/connect/send/receive | `src/interpreter/native_functions/network.rs`, `tests/net_test.kujo` | available generic primitive | usable, bounded receive policy exists |
| Programmable HTTP server/routes | `http_server`, `http_listen`, route tests; Kujo commit `7e3cd9d` | available generic primitive | usable; inbound request bodies are capped at 8 MiB before route dispatch; streaming and concurrent production serving remain application gaps |
| Static HTTPS server | `src/serve_http.rs` accepts cert/key | available CLI mechanism | not a TLS socket API |
| TLS client/server socket and STARTTLS upgrade | `tls_connect`, `tls_acceptor`, `tls_upgrade_client`, `tls_upgrade_server`, `tls_send`, `tls_receive`; Kujo commit `32df023` | available generic primitive | integrated into Email host readiness; SMTP transport integration remains |
| Certificate inspection/SNI/hostname verification | `tls_info` and mandatory verification in `src/interpreter/native_functions/tls.rs`; round-trip test | available generic primitive | SHA-256 fingerprints and negotiated protocol/cipher exposed without key material |
| DNS MX/TXT/PTR/TLSA lookup | `dns_lookup_*`; Kujo commit `5d9fdc2` | available generic primitive | integrated into Email DNS verification with bounded deterministic envelopes |
| DNSSEC validation awareness | per-record proof plus envelope status in `kujo.dns.lookup.v1` | available generic primitive | DANE callers must fail closed unless status is `SECURE` |
| SQLite/WAL and transactions | unified `db_*` builtins and examples | available generic primitive | used by local queue foundation |
| RSA/HMAC/SHA and private-file write | standard library and crypto tests | available generic primitives | DKIM relaxed canonicalization and RSA-SHA256 signing implemented in Email; lifecycle/DNS/wire integration remains |
| Precise per-socket timeout configuration | bounded runtime TCP/TLS policy applies connect/read/write timeouts; DNS exposes bounded options | partial generic primitive | Email still needs a narrowly scoped programmable socket-timeout surface for destination policy tuning |

No generic gap has been hidden behind a large Rust Email implementation. Reusable DNS, TLS and bounded inbound HTTP handling were added to Kujo core and pushed before Email integration. Production SMTP remains incomplete because Email's listener/scheduler, inbound verification/parsing and remaining delivery controls are not yet complete, not because TLS/DNS were replaced by an external MTA.
