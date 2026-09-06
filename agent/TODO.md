# Kujo Email v1 execution checklist

- [x] Phase 00 — discovery and contracts
  - phases/00-project-brief.md
- [x] Phase 01 — canonical models and deterministic policy
  - phases/01-contracts-policy.md
- [x] Phase 02 — durable queue and submission surfaces
  - phases/02-submission-queue.md
- [x] Phase 03 — SMTP, TLS, DNS, delivery and inbound
  - phases/03-protocol-data-plane.md
- [x] Phase 04 — feedback, suppression, reputation and operations
  - phases/04-reputation-operations.md
- [x] Phase 05 — hardening, scale, documentation and release evidence
  - phases/05-hardening-release.md

Trace every R01–R76 row in `docs/TRACEABILITY.md`; never mark completion without linked evidence.

## Remaining runtime hardening

- [ ] Resolve PH-08 in the related Kujo runtime, outside this repository: implement and verify the imported VM callback bridge with capture, capability, error and recursion parity tests. Evidence: `docs/KUJO_CAPABILITY_GAPS.md` and `evidence/capability-gaps/imported-callback.kujo`.
- [ ] Re-run isolated Workcell hostile fixtures; blocked by the stopped local Colima VM. The required local image is built; use the explicit local Docker endpoint and a shared temporary directory documented in `evidence/precert-hardening/README.md`.

Complete the broader exhaustive review before claiming the entire
pre-certification sweep is finished. These items are additional to the ten
external gates below.

## Remaining production-certification gates

Execution details, required operator inputs, safety stops and evidence contracts
are in `agent/PRODUCTION_CERTIFICATION_HANDOFF.md`.

- [x] Bounded sustained single-node load, two-node scheduling and fuzz evidence.
- [x] Local Ubuntu systemd activation, soak, forced restart and reboot recovery.
- [ ] Certify a selected external S3-compatible vendor and bucket.
- [ ] Run a production PostgreSQL backup/restore drill after selected-service credentials are provided.
- [ ] Deploy a public host with stable IP and production TLS certificates.
- [ ] Apply and verify public DNS plus provider-controlled PTR/rDNS after DNS-provider credentials and authority are provided.
- [ ] Obtain a fresh signed external open-relay receipt after the public listener is deployed.
- [ ] Prove live SPF, DKIM, DMARC, MTA-STS and TLS-RPT behavior after public DNS authority is provided.
- [ ] Exercise live direct-to-MX delivery and configured relay fallback after public-host and relay credentials are provided.
- [ ] Exercise public inbound SMTP, unsubscribe and signed webhook endpoints after the public host is deployed.
- [ ] Enroll and ingest real Google, Yahoo and Microsoft provider feedback using external provider accounts and credentials.
- [ ] Meet defined medium/high-volume performance and production-host soak gates on the selected external service.
