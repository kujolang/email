# Handoff

## Current Status
Email `5bd0179` passes uninterrupted `make verify`, 142/142 Eval, PackWrite
and strict product Spec. Authorized atomic quarantine release preserves caller
transactions; SMTP fixtures use explicit DMARC and observed startup state.
Read `evidence/quarantine-release/README.md` and the linked continuation audit
for accepted inputs, failed attempts and separately pushed Kujo/Workcell fixes.

SQLite is migration 41; PostgreSQL is migration 9 with 40 backup tables.
Drain and stop all PostgreSQL nodes before upgrading. Older archives require
their matching restore binary. See `docs/QUARANTINE_RELEASE.md`.

## Completed Phases
All six PackWrite phases satisfy their generic acceptance mapping. Historical
hardening, protocol, storage, systemd and measured performance evidence remain
indexed in `evidence/INDEX.md`; this does not complete production certification.

## Known Issues
All ten external gates remain open in `agent/TODO.md`. Capacity, deliverability
and production-host acceptance are unproved. Use `docs/PRODUCTION_READINESS.md`
as the current assessment, including the limits of local performance evidence.
Published Kujo 1.3.1 predates required callback fixes; retain source/binary
provenance when selecting a runtime (`docs/KUJO_CAPABILITY_GAPS.md`).

## Next Agent Notes
Canonical diagnostics are `kujo doctor email`. Validate from this checkout with
`make verify KUJO=/path/to/verified/kujo`, preserving raw output under Muzzle.
Follow `agent/PRODUCTION_CERTIFICATION_HANDOFF.md` for operator inputs and
external execution. Local fixtures authorize no public deployment, Internet
mail, production credentials or certification claim.
