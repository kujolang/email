# Handoff

## Current Status
Source-pinned runtime campaign is in progress: Kujo `3efa60c`, Email `d10e6f0`.
Baseline Eval failed 141/142 at concurrent CAS publication. A separate,
deterministically reproduced tenant-directory permission race is fixed and
focused tests pass on both runtimes. Full verification and renewed isolated
Workcell are pending. Read `evidence/source-pinned-certification/README.md`.
Prior `bc188e2` acceptance passed 142/142 and isolated Workcell; preserve its
dated scope in `evidence/quarantine-release/README.md`.

SQLite is migration 41; PostgreSQL is migration 9 with 40 backup tables.
Drain and stop all PostgreSQL nodes before upgrading. Older archives require
their matching restore binary. See `docs/QUARANTINE_RELEASE.md`.

## Completed Phases
The six PackWrite phases retain their generic acceptance mapping. Dated local
evidence remains indexed in `evidence/INDEX.md`; it does not close certification.

## Known Issues
All ten external gates remain open in `agent/TODO.md`. Capacity, deliverability
and production-host acceptance are unproved. `docs/PRODUCTION_READINESS.md`
is authoritative. The new host binary has exact source/build provenance;
the retained Linux Workcell binary's source attribution remains unknown.
Published Kujo 1.3.1 predates required callback fixes.

## Next Agent Notes
Canonical diagnostics are `kujo doctor email`. Use `docs/VERIFICATION.md` for
cold native-fuzz preparation, focused checks and full verification. Preserve
raw output under Muzzle and renew evidence only after matching checks pass.
Follow `agent/PRODUCTION_CERTIFICATION_HANDOFF.md` for external operator work.
Local fixtures authorize no public deployment, Internet mail, production
credentials or certification claim.
