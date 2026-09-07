# Handoff

## Current Status
Current audit: read `docs/audits/repository-hardening.md`,
`evidence/repository-hardening/README.md` and `docs/PRODUCTION_READINESS.md`.
Email implementation c8aad0b closes 15 findings. Full product Eval passes
140/140; focused Eval 3/3; staged repository verification, Workcell integrity,
protocol/native fuzz and final documentation gates are recorded. Verification
is staged, not an uninterrupted command. SQLite migration 40 adds query indexes;
rollback to older binaries requires a pre-v40 backup. PostgreSQL remains v8.
All ten external gates remain open. A supported authorized quarantine-release
workflow is also missing: this is repository-local contract work, not an account
requirement. No production-capacity claim follows from faster SQL queries.
Earlier runtime callback fixes and certification evidence remain historical.

Pack remains valid and implementation is advancing through bounded Loop
Engineering slices. PostgreSQL schema v8 feedback authority is committed. The
S3-compatible storage is closed. Encrypted identity-bound PostgreSQL database
backup/restore and real current-signature ClamAV interoperability are closed.
The explicit Kujo supervised-service scheduler primitive is pushed, bounded
sustained load/fuzz evidence passes, and all five Email units pass local Ubuntu
systemd activation, soak, forced restart and VM reboot recovery.

## Completed Phases
All six PackWrite execution phases satisfy their generic mapping and fail-closed
acceptance criteria. This does not declare the R01–R76 Definition of Done or
production certification complete; remaining external gates are explicit in
`agent/TODO.md` and `docs/PRODUCTION_READINESS.md`.

## Completed Slices
- Canonical contracts, SQLite/WAL queue and submission surfaces.
- SMTP/TLS/DNS/direct/relay/inbound/feedback/agent surfaces and offline gates.
- PostgreSQL schemas v1-v8 for cluster queue, control, policy, service and
  feedback authority.
- Shared-filesystem and S3-compatible blob backends with PostgreSQL lifecycle.
- PostgreSQL schema-v8 metadata backup, empty-target restore and crash
  reconciliation using owner-only authenticated-encryption artifacts.
- Real ClamAV 1.5.4 loopback daemon certification with officially verified,
  fresh CVD databases and identical body-free VM/interpreter clean/EICAR results.
- Kujo core `--scheduler-no-timeout` for trusted externally supervised services,
  with the fail-closed 120-second default preserved for ordinary programs.
- Sixty-four-message HTTPS/SMTP load, 32-message/two-node scheduling, repeated
  dual-runtime protocol corpus and 120-second native decompression targets.
- Five-unit x86-64 Ubuntu 24.04 systemd activation, 130-second soak, forced
  restart and VM stop/start recovery.

## Known Issues
Live DNS, public IP, provider feedback credentials, production delivery,
external-S3 certification, live production PostgreSQL restore drills, Linux
ClamAV refresh/production-host soak and production-scale load are not assumed
available. These remain explicit evidence gates, not hidden completion claims.

## Next Agent Notes
Local implementation/evidence work is complete for the current hardening slice.
Continue only with an authorized public host/domain, DNS/PTR authority, external
S3/database targets and provider enrollments. Do not treat the local Colima
receipt as public Internet certification.

Use `agent/PRODUCTION_CERTIFICATION_HANDOFF.md` as the ordered operator-input,
safety, execution, evidence and closeout checklist for every remaining gate.
