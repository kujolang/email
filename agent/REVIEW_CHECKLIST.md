# Review Checklist

## Scope
- [x] All R01–R76 rows have a disposition and evidence link.
- [x] V1 stays delivery/control-plane focused; IMAP/JMAP/webmail remain future.

## Architecture
- [x] Control/data plane boundaries and canonical models are enforced.
- [x] Multi-domain/tenant/pool/storage contracts avoid rewrite traps.
- [x] External dependencies are narrow, licensed, and replaceable.

## Protocol and security
- [x] SMTP state, bounds, TLS, relay authorization, MIME, webhooks, and credentials fail closed.
- [x] Open-relay, cross-tenant, SSRF, replay, downgrade, crash and hostile-input tests pass.

## Deliverability
- [x] SPF/DKIM/DMARC/MTA-STS/TLS-RPT and provider data are current and tested in bounded local/fixture profiles; live public certification remains separate.
- [x] Suppression, feedback, Guard, warmup and pools are deterministic and explainable.

## Agent contracts
- [x] CLI/API/SDK/MCP share canonical versioned schemas and scoped permissions.
- [x] Machine-only usability Eval passes without prose scraping.

## Evidence
- [x] Spec, Eval, RunLedger, benchmark, fuzz, interoperability, repeatability, and recovery artifacts are indexed.
- [x] Every incomplete feature is explicit in production readiness.

## Current hardening slice

- [x] Explicit supervised-service lifetime preserves the finite ordinary-program default.
- [x] Sixty-four-message single-node and 32-message/two-node receipts validate.
- [x] Repeated protocol and native decompression fuzz receipts validate.
- [x] All five units pass local Ubuntu activation, soak, forced restart and VM reboot recovery.
- [x] Focused Eval passes 12/12 without making a production-capacity or public-network claim.
