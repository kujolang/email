# Decisions

## Confirmed Decisions
- Repository is `email` and implementation is Kujo-first.
- Core is not Postfix, Stalwart, Postal, or another MTA.
- Local/offline mode is default and Internet delivery requires explicit opt-in.
- Canonical Doctor namespace is `kujo doctor email`.
- Production claims require evidence.

## Open Decisions
- Selection and live certification of the operator's S3-compatible service.

## Decision Log
Every decision must cite requirement IDs and evidence.

## 2026-09-05 — S3-compatible backend

- R21/R27/R52/R56: preserve `blob:sha256:` and PostgreSQL reference/lifecycle
  contracts while selecting S3 through the `s3-config:` root scheme.
- R06/R41/R51: require separate exact-mode-0600 config/credential files, public
  HTTPS, per-request private-network denial, DNS pinning, redirect refusal and
  bounded timeouts in production.
- R58: use deterministic SigV4 and public credential fingerprints/request
  hashes; never emit credentials, endpoints, cache paths or bodies.
- R57/R68: keep backup manifests in the existing private filesystem backup CAS
  for this version and prove S3-to-filesystem backup plus filesystem-to-S3
  restore after injected remote loss.
- Evidence: `evidence/s3-object-store/README.md`.

## 2026-09-05 — PostgreSQL disaster recovery

- R21/R42/R55/R57/R68: use PostgreSQL custom-format logical archives for the
  exact schema-v8 metadata inventory and preserve shared-CAS backup separately.
- R04/R41/R58: keep database credentials in a mode-0600 libpq service file,
  bind it to Kujo's active connection by database identity and exported
  snapshot, and encrypt every archive before publication with a separately
  managed owner-only key.
- R03/R47/R57: bind tool/service/schema/count identities into deterministic
  plans, require exact plan/apply, restore only into an empty database and use
  durable started/completed receipts plus explicit reconciliation after an
  ambiguous post-commit process death.
- External tools remain narrow PostgreSQL-provided adapters: `pg_dump`,
  `pg_restore` and `psql`. Evidence: `evidence/postgres-database-dr/README.md`.

## 2026-09-05 — Current-signature ClamAV certification

- R34/R36/R51/R69: keep malware detection outside the Email protocol core, but
  certify the Kujo-native bounded INSTREAM adapter against a real ClamAV 1.5.4
  daemon rather than only a protocol fixture.
- R04/R06: bind the unauthenticated daemon to loopback, require explicit stream,
  scan, file, time, recursion, file-count, queue and worker limits, and reject a
  daily database older than 48 hours.
- R15/R45/R58: retain only the versioned engine/database/hash/policy/result
  receipt; databases, message fixtures, daemon logs and local paths remain out
  of source control and ordinary agent output.
- Evidence: `evidence/clamav-live/README.md` and `certification.json`.
