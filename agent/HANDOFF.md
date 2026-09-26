# Handoff

## Current Status
Source-pinned acceptance passes: Kujo `3efa60c`, Email checkpoint `72286f5`.
Uninterrupted `make verify` passes 142/142 Eval. Linux Workcell passes 27
top-level calls, 14 controlled children and four config checks; network none,
integrity and cleanup verified. Both runtime builds have exact source pins.
The CAS directory permission race is fixed with dual-engine boundary tests
and 160 successful concurrent writes. The initial 141/142 failure and failed
isolation attempts remain in `evidence/source-pinned-certification/README.md`.

SQLite is migration 41; PostgreSQL is migration 9 with 40 backup tables.
Drain and stop all PostgreSQL nodes before upgrading. Older archives require
their matching restore binary. See `docs/QUARANTINE_RELEASE.md`.

## Completed Phases
The six PackWrite phases retain their generic acceptance mapping. Dated local
evidence remains indexed in `evidence/INDEX.md`; it does not close certification.

## Known Issues
All ten external gates remain open in `agent/TODO.md`. Capacity, deliverability
and production-host acceptance are unproved. `docs/PRODUCTION_READINESS.md`
is authoritative. Kujo follow-ups concern temporary-directory permissions
(mitigated here) and the mutable native-fuzz nightly selector.
Published Kujo 1.3.1 predates required callback fixes.

## Next Agent Notes
Canonical diagnostics are `kujo doctor email`. Use `docs/VERIFICATION.md` for
cold native-fuzz preparation, focused checks and full verification. Preserve
raw output under Muzzle and renew evidence only after matching checks pass.
Follow `agent/PRODUCTION_CERTIFICATION_HANDOFF.md` for external operator work.
Local fixtures authorize no public deployment, Internet mail, production
credentials or certification claim.
