# Kujo Email v1 execution checklist

- [ ] Phase 00 — discovery and contracts
  - phases/00-project-brief.md
- [ ] Phase 01 — canonical models and deterministic policy
  - phases/01-contracts-policy.md
- [ ] Phase 02 — durable queue and submission surfaces
  - phases/02-submission-queue.md
- [ ] Phase 03 — SMTP, TLS, DNS, delivery and inbound
  - phases/03-protocol-data-plane.md
- [ ] Phase 04 — feedback, suppression, reputation and operations
  - phases/04-reputation-operations.md
- [ ] Phase 05 — hardening, scale, documentation and release evidence
  - phases/05-hardening-release.md

Trace every R01–R76 row in `docs/TRACEABILITY.md`; never mark completion without linked evidence.

## Remaining production-certification gates

- [x] Bounded sustained single-node load, two-node scheduling and fuzz evidence.
- [x] Local Ubuntu systemd activation, soak, forced restart and reboot recovery.
- [ ] Certify a selected external S3-compatible vendor and bucket.
- [ ] Run a production PostgreSQL backup/restore drill against the selected service.
- [ ] Deploy a public host with stable IP and production TLS certificates.
- [ ] Apply and verify public DNS plus provider-controlled PTR/rDNS.
- [ ] Obtain a fresh signed external open-relay receipt for the public listener.
- [ ] Prove live SPF, DKIM, DMARC, MTA-STS and TLS-RPT behavior.
- [ ] Exercise live direct-to-MX delivery and configured relay fallback.
- [ ] Exercise public inbound SMTP, unsubscribe and signed webhook endpoints.
- [ ] Enroll and ingest real Google, Yahoo and Microsoft provider feedback.
- [ ] Meet defined medium/high-volume performance and production-host soak gates.
