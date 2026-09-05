# PostgreSQL multi-node scheduler and delivery evidence

The cluster scheduler gates exercise canonical PostgreSQL queue ownership and
shared-CAS message materialization through the production relay-delivery path.
The schema stores immutable execution and normalized attempt evidence, plus the
submission-time IP-pool identity selected for each recipient.

`tests/postgres_cluster_scheduler.sh` proves one supervised worker resolves a
body-free manifest and its content-addressed parts, verifies an audited local
control snapshot, signs the message, completes authenticated STARTTLS delivery,
and commits the recipient, queue, execution, attempt and trace result to
PostgreSQL. The selected IP pool is identical in PostgreSQL and the worker's
noncanonical SQLite projection.

`tests/postgres_cluster_scheduler_race.sh` runs two independent scheduler nodes
against eight messages. Each node completes exactly four deliveries while
PostgreSQL records eight unique executions and attempts and the independent
SMTP fixture observes exactly eight authenticated sessions.

`tests/cluster_delivery_result_test.kujo` proves deterministic 4xx deferral,
5.1.1 hard-bounce suppression before a second queue insertion, and expired
post-network ambiguity quarantine without blind retry.
`tests/postgres_cluster_projection_conflict.sh` poisons a node-local projection
and proves the worker defers before recording an execution or opening a delivery
attempt.

This evidence does not claim shared credential, domain, DKIM-key, reputation,
warmup or service-control authority, global CAS retention, or sustained
multi-node production throughput.
