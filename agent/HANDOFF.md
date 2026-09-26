# Handoff

## Current Status
Program snapshot `bc188e2` implements nine validated hardening fixes and passes
uninterrupted make verify with 142/142 Eval, zero failures/skips.
Updated Workcell passes 21 top-level Kujo runs,
14 controlled child starts and four configuration checks with network disabled.
Read `docs/audits/repository-hardening-2026-09-25.md` for exact scope and failures.
Input-bound acceptance: `evidence/quarantine-release/README.md`.

SQLite is migration 41; PostgreSQL is migration 9 with 40 backup tables.
Drain and stop all PostgreSQL nodes before upgrading. Older archives require
their matching restore binary. See `docs/QUARANTINE_RELEASE.md`.

## Completed Phases
The six PackWrite phases retain their generic acceptance mapping. Dated local
evidence remains indexed in `evidence/INDEX.md`; it does not close certification.

## Known Issues
All ten external gates remain open in `agent/TODO.md`. Capacity, deliverability
and production-host acceptance are unproved. `docs/PRODUCTION_READINESS.md`
is authoritative. Fresh host/Workcell binaries are identified by hash but have
unknown source attribution; reproduce release acceptance on the selected
source-pinned runtime. Published Kujo 1.3.1 predates required callback fixes.

## Next Agent Notes
Canonical diagnostics are `kujo doctor email`. Use `docs/VERIFICATION.md` for
cold native-fuzz preparation, focused checks and full verification. Preserve
raw output under Muzzle and renew evidence only after matching checks pass.
Follow `agent/PRODUCTION_CERTIFICATION_HANDOFF.md` for external operator work.
Local fixtures authorize no public deployment, Internet mail, production
credentials or certification claim.
