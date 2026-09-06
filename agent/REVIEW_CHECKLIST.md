# Review Checklist

## Scope
- [ ] All R01–R76 rows have a disposition and evidence link.
- [ ] V1 stays delivery/control-plane focused; IMAP/JMAP/webmail remain future.

## Architecture
- [ ] Control/data plane boundaries and canonical models are enforced.
- [ ] Multi-domain/tenant/pool/storage contracts avoid rewrite traps.
- [ ] External dependencies are narrow, licensed, and replaceable.

## Protocol and security
- [ ] SMTP state, bounds, TLS, relay authorization, MIME, webhooks, and credentials fail closed.
- [ ] Open-relay, cross-tenant, SSRF, replay, downgrade, crash and hostile-input tests pass.

## Deliverability
- [ ] SPF/DKIM/DMARC/MTA-STS/TLS-RPT and provider data are current and tested.
- [ ] Suppression, feedback, Guard, warmup and pools are deterministic and explainable.

## Agent contracts
- [ ] CLI/API/SDK/MCP share canonical versioned schemas and scoped permissions.
- [ ] Machine-only usability Eval passes without prose scraping.

## Evidence
- [ ] Spec, Eval, RunLedger, benchmark, fuzz, interoperability, repeatability, and recovery artifacts are indexed.
- [ ] Every incomplete feature is explicit in production readiness.

## Current hardening slice

- [x] Explicit supervised-service lifetime preserves the finite ordinary-program default.
- [x] Sixty-four-message single-node and 32-message/two-node receipts validate.
- [x] Repeated protocol and native decompression fuzz receipts validate.
- [x] All five units pass local Ubuntu activation, soak, forced restart and VM reboot recovery.
- [x] Focused Eval passes 12/12 without making a production-capacity or public-network claim.
