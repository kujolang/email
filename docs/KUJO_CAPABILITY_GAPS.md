# Kujo capability-gap report

Verified against the current local `kujolang/kujo` source, tests and standard-library inventory on 2026-08-31.

| Capability | Evidence | Classification | Disposition |
|---|---|---|---|
| Raw TCP listen/accept/connect/send/receive | `src/interpreter/native_functions/network.rs`, `tests/net_test.kujo` | available generic primitive | usable, bounded receive policy exists |
| Programmable HTTP server/routes | `http_server`, `http_listen`, route tests | available generic primitive | usable; streaming-body and per-connection bounds need focused verification |
| Static HTTPS server | `src/serve_http.rs` accepts cert/key | available CLI mechanism | not a TLS socket API |
| TLS client/server socket and STARTTLS upgrade | no builtin/source/test found in targeted search | generic runtime gap | blocking production SMTP; add capability-gated reusable primitives in Kujo core |
| Certificate inspection/SNI/hostname verification | no Kujo socket-level API found | generic runtime gap | same core slice as TLS sockets |
| DNS MX/TXT/PTR/TLSA lookup | no record-aware builtin/source/test found | generic runtime gap | add bounded resolver primitives with deterministic result/error contracts |
| DNSSEC validation awareness | no builtin found | generic/runtime + OS resolver boundary | required before DANE; advanced deferred |
| SQLite/WAL and transactions | unified `db_*` builtins and examples | available generic primitive | used by local queue foundation |
| RSA/HMAC/SHA and private-file write | standard library and crypto tests | available generic primitives | DKIM-specific canonicalization/encoding still required |
| Precise per-socket timeout configuration | network policy applies runtime timeouts but no programmable socket API found | generic runtime gap | include in TLS/socket capability slice |

No generic gap has been hidden behind a large Rust Email implementation. Production SMTP/TLS/DNS slices remain blocked until reusable Kujo runtime work is completed and tested for VM/interpreter parity.

