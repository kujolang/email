# Sustained local hardening evidence

This directory contains content-free, schema-validated receipts from the
bounded local hardening campaign. The raw compiler, server, PostgreSQL,
protocol and libFuzzer output remains in the corresponding Muzzle log.

The campaign exercises 64 HTTPS submissions and 64 inbound SMTP sessions on a
single node, 32 once-only deliveries shared by two PostgreSQL scheduler nodes,
five deterministic parser campaigns in each Kujo runtime, and two native
decompression fuzz targets for 120 seconds each.

These macOS loopback measurements find regressions and prove the historical
120-second top-level scheduler deadline no longer terminates explicitly
supervised Email services. Live local Linux supervision evidence is separate
under `evidence/systemd-live/`. Neither result is public interoperability
evidence or a production-capacity claim.
