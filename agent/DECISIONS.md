# Decisions

## Confirmed Decisions
- Repository is `email` and implementation is Kujo-first.
- Core is not Postfix, Stalwart, Postal, or another MTA.
- Local/offline mode is default and Internet delivery requires explicit opt-in.
- Canonical Doctor namespace is `kujo doctor email`.
- Production claims require evidence.

## Open Decisions
- Selection and live certification of the operator's S3-compatible service.
- PostgreSQL database backup technology for complete cluster disaster recovery.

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
