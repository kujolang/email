# PostgreSQL cluster service authority evidence

The focused fixture provisions two independent nodes against schema v7, proves deterministic plan hashes, rejects a mismatched hash and stale generation, preserves `PAUSED` during re-registration, and observes `RUNNING` after an explicit resume.

Two processes then race for one per-peer slot. PostgreSQL advisory locking permits one atomic cross-node admission and returns a stable capacity reason for the other. Expired leases recover deterministically. Shared heartbeats expose both nodes, while a poisoned SQLite control row cannot influence cluster status.

`tests/postgres_cluster_scheduler.sh` and `tests/postgres_cluster_scheduler_race.sh` exercise the authority from the real supervised scheduler path. VM/interpreter projection equality, the status JSON Schema, Muzzle output, Eval results, and RunLedger receipt provide the release evidence.

The fixture contains no message body or credential values in service controls, heartbeats, leases, status, or evidence.

Focused Muzzle verification passed in 187,182 ms. The retained local log and
report are identified by run
`postgres-cluster-service-1788629185865-a75e7a9f2dea4e2387fd6e80dc55c9b2`;
the committed content-free receipt is `muzzle-result.json`.

The focused Eval suite passed 6/6 checks in 184,740 ms. It reran the authority,
canonical scheduler and two-node scheduler gates, then verified the schema,
capability-gap record and evidence boundary.

RunLedger receipt
`2026-09-05-gpt-5-implement-postgresql-authoritative-service-control-and-health-for-kujo-email-cluster-services-001`
finished with status `pass` and correlates the focused Eval run.
