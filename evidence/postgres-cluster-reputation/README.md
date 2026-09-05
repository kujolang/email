# PostgreSQL cluster reputation and warmup evidence

This slice makes PostgreSQL schema v6 the authoritative dynamic policy source
for cluster delivery. It does not claim that provider enrollment, public
feedback endpoints, service supervision or sustained production load is
complete.

`tests/postgres_cluster_reputation.sh` uses an isolated real PostgreSQL
database and independent Kujo processes to prove:

- CLI reputation and warmup mutations write PostgreSQL rather than node-local
  SQLite;
- two nodes racing under a concurrency ceiling of one produce exactly one
  reservation and one deterministic pre-network deferral;
- canonical network execution refuses a lease that lacks a shared guard
  reservation;
- an accepted delivery creates immutable, idempotent `attempted` and
  `accepted` signals;
- a normalized complaint creates one immutable shared feedback signal and an
  exact replay creates no duplicate;
- shared attempt history enforces the hourly rate ceiling;
- fresh bounded Google Postmaster and Microsoft SNDS observations can
  quarantine their destination before network execution;
- corrupt or structurally inconsistent provider JSON fails closed;
- poisoning node-local reputation and warmup tables cannot change the shared
  decision;
- VM and interpreter projections are byte-identical; and
- status, decisions and evidence exclude recipients, bodies and credentials
  and validate against versioned JSON Schemas.

`tests/postgres_cluster_scheduler.sh` proves the ordinary canonical scheduler
cannot cross the network boundary without PostgreSQL guard authority and that
delivery outcomes produce shared signals. `tests/postgres_cluster_scheduler_race.sh`
adds an eight-message, two-node authenticated STARTTLS relay campaign with
eight unique allowed guard decisions and sixteen delivery signals.

Machine contracts are `schemas/cluster-reputation-status.schema.json`,
`schemas/cluster-warmup-status.schema.json` and the extended
`schemas/cluster.schema.json`. The implementation is
`src/cluster_reputation.kujo`, with schema/queue integration in
`src/cluster.kujo` and CLI/scheduler integration in `src/main.kujo`.

Focused Eval passes 6/6 in `eval_results/postgres-cluster-reputation/` in
167,256 ms. Muzzle run
`postgres-cluster-reputation-1788624218797-c4f996762efb44619e253ae88d4074f8`
completed with exit code 0 in 159,530 ms while retaining the full raw log
outside normal agent context.

Remaining boundaries are explicit: existing DSN/ARF/unsubscribe HTTP ingestion
still needs a PostgreSQL-canonical cluster mutation path, service-control state
is still node-local, and no live provider or sustained-load evidence is claimed.
