# Decisions

## Confirmed Decisions
- Repository is `email` and implementation is Kujo-first.
- Core is not Postfix, Stalwart, Postal, or another MTA.
- Local/offline mode is default and Internet delivery requires explicit opt-in.
- Canonical Doctor namespace is `kujo doctor email`.
- Production claims require evidence.

## Open Decisions
- Exact minimal Kujo runtime additions for TLS and DNS after capability reproductions.
- PostgreSQL backend timing after stable storage interface and single-node recovery evidence.

## Decision Log
Every decision must cite requirement IDs and evidence.
