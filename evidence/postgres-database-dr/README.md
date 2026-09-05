# PostgreSQL database disaster-recovery evidence

This slice adds plan/apply encrypted backups and empty-target restores for the
PostgreSQL-authoritative cluster profile. The backup inventory is fixed to all
38 schema-v8 tables and the exact eight-entry migration history. Backup refuses
active nodes, sends, executions, services, heartbeats or connection leases,
then exports a PostgreSQL snapshot under an advisory/table lock so the external
dump must connect to the same database and observe the same transaction state.

`pg_dump`, `pg_restore` and `psql` run as explicit argv processes with cleared
environments, bounded time/output and a mode-0600 libpq service file. A
database identity query binds the service file to Kujo's existing connection;
the exported snapshot supplies an additional backup-side binding. Tool and
service fingerprints are part of deterministic plans. Service files must use
`sslmode=verify-full` plus `sslrootcert` outside the double-gated loopback test
profile. Credentials never enter process arguments, CLI output or receipts.

Raw custom archives exist only as exact-scope mode-0600 staging files. Kujo's
streaming AES-256-GCM framing authenticates and encrypts them before atomic
publication. Restore authenticates the encrypted archive, checks its plaintext
identity and validates the archive table-of-contents before a single-transaction
`pg_restore`. Exact table, migration and row-count digests are verified after
restore. Durable started/completed receipts make replay idempotent and require
an explicit reconciliation plan if a process dies after PostgreSQL commits but
before completion evidence is published.

`tests/postgres_cluster_database_dr.sh` proves deterministic plans, wrong-plan
denial, service-file mode and database-identity denial, quiescence refusal,
real process kills after completed `pg_dump` and committed `pg_restore`, stale
staging recovery, wrong-key and archive-tamper rejection before mutation,
empty-target enforcement, exact 38-table row-count restoration, idempotent
replay, explicit reconciliation, private file modes, JSON Schema conformance
and output redaction. The test uses independent PostgreSQL 14 command-line
tools against disposable databases rather than treating Kujo as its own oracle.

The reusable capability contract is
`evidence/capability-gaps/private-stream-encryption-mode-gap.kujo`. It proves in
both Kujo runtimes that encrypted and decrypted stream outputs are created mode
0600 and round-trip by hash. Raw logs are retained by Muzzle; checked-in
receipts and Eval summaries contain no database URLs, paths, passwords, keys or
message bodies.

Muzzle run
`postgres-database-dr-1788642409624-b6d1878340a741df95c9af84f1e1ee2a`
completed successfully in 93,085 ms. Its compact receipt is
`muzzle-result.json`; full logs remain in ignored local Muzzle storage.

Eval suite `eval.postgres-database-dr.json` passed 8/8 gates in 91,134 ms.
Machine summaries, the report and artifact manifest are preserved under
`eval_results/postgres-database-dr/`.

Live production restore drills remain required per deployment. Operators must
test their exact PostgreSQL major version, TLS service configuration, backup
key store, off-host archive replication, retention policy, RPO/RTO, restore
capacity and scheduled rotation. This local evidence does not claim a live
cross-region backup, managed-service snapshot, or production disaster drill.
