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

- [x] Resolve PH-08 in Kujo: `c3522a8` and `114a5a9` are pushed; eight callback/native-byte contracts pass across VM/interpreter on Linux and macOS. Use a source build containing these fixes; published 1.3.1 predates them. Evidence: `docs/KUJO_CAPABILITY_GAPS.md` and `evidence/runtime-followup/README.md`.
- [x] Re-run isolated Workcell hostile fixtures with the corrected Linux runtime: `wc-e28295137c614f6c9fee1f1fc8495cd0` passes at Email `01974a5`, with receipt integrity and cleanup verified. The existing Colima VM is restored. The endpoint-pinning/no-pull wrapper is retained in the follow-up evidence.
- [x] Complete final repository verification and follow-up Eval: uninterrupted `make verify`, 137/137 product Eval, PackWrite and strict product Spec pass at `d85a5ff`; refreshed follow-up Eval passes 3/3. Binary/source provenance and unsuccessful attempts are retained in `evidence/runtime-followup/`.

The manual review scope and standards retrieval limits are recorded in
`evidence/runtime-followup/review.md`. Deep-security-scan remains skipped at the
user's direction. Local fixture evidence does not establish exhaustive defect
absence or production capacity. The ten external gates below remain separate.

## Repository audit follow-ups

- [x] Source-pinned host/Linux acceptance at Email `72286f5` and Kujo `3efa60c`: atomic CAS tenant publication, six dual-engine boundary cases, 160 successful concurrent writes, full 142/142 Eval and isolated 27-call Workcell pass. See `evidence/source-pinned-certification/README.md`.
- [x] MH15 — Authorized quarantine-release CLI and Kujo module implemented and pushed through `5bd0179`. Uninterrupted verification and 142/142 Eval pass, including SQLite/PostgreSQL authority, replay, caller-transaction preservation and process-kill recovery. Updated isolated Workcell passes with integrity and cleanup verified. See `evidence/quarantine-release/README.md`.
- [x] Upstream Kujo: global `contains` type metadata matches established runtime results (`1b694de`), and early returns preserve the inference depth budget (`d054d87`). Static and dual-engine regressions pass; both commits are pushed to the runtime branch. Preserve Email's integer-predicate handling.
- [x] Historical upstream Kujo: `4c64b91` pins nightly-2026-09-05, cargo-fuzz 0.13.2 and the independent lock. Five runner contracts and five bounded native targets passed. This change is absent from the selected `3efa60c` source; reconcile the active runner separately. Current actual compiler identity and the cross-repository follow-up are in `evidence/source-pinned-certification/README.md`.
- [x] Upstream Workcell: `e2915a3` preserves Docker selectors, forbids implicit pulls and excludes undeclared config proxies. Required Kujo 1.2.1 gates pass, including 249 release checks and 23 adapter tests. Real Colima and isolated Email runs pass without the endpoint wrapper; see `../workcell/docs/email-endpoint-hardening.md`.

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
- [ ] Prove live SPF, DKIM, DMARC, MTA-STS and TLS-RPT behavior after external DNS-provider credentials and public DNS authority are provided.
- [ ] Exercise live direct-to-MX delivery and configured relay fallback after public-host and relay credentials are provided.
- [ ] Exercise public inbound SMTP, unsubscribe and signed webhook endpoints after the public host is deployed.
- [ ] Enroll and ingest real Google, Yahoo and Microsoft provider feedback using external provider accounts and credentials.
- [ ] Meet defined medium/high-volume performance and production-host soak gates on the selected external service.
