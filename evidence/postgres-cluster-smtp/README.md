# PostgreSQL authenticated SMTP submission evidence

`tests/postgres_cluster_smtp_submission.sh` starts two independent Kujo SMTP
submission nodes with copied, audited control-plane snapshots. A standards-based
Python client negotiates STARTTLS, authenticates with the scoped credential and
submits the identical message through each node.

Both submissions converge on one payload-bound PostgreSQL identity. The gate
asserts one canonical submission, recipient and queue row, two immutable events,
one quota decision and one recipient charge. No local message row or raw SMTP
spool remains. The shared-CAS manifest validates against the canonical schema,
identifies SMTP transport, references its body by digest and exposes neither
body content nor credentials.

This evidence covers acceptance and replay, not PostgreSQL-backed outbound
scheduling or delivery.
