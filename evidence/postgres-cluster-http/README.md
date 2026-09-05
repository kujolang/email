# PostgreSQL multi-node HTTP acceptance evidence

`tests/postgres_cluster_http.sh` creates an isolated PostgreSQL database, an
exact-mode shared CAS and two independent Email API node processes. Both nodes
use the same audited local control-plane snapshot and exact published
configuration version/digest.

The gate proves:

- a simultaneous identical submission produces one new acceptance and one free
  idempotent replay;
- PostgreSQL contains one submission, two recipient/queue rows, four immutable
  events, one limit decision and one exact shared quota charge;
- neither node creates a canonical local SQLite message row;
- trace, queue status and suppression changes are visible across nodes;
- privileged suppression removal requires an audit reason and persists an audit
  record;
- suppression, idempotency conflict and quota denial occur before queue growth;
- a future scheduled timestamp is retained; and
- the shared-CAS manifest validates against
  `schemas/cluster-message-manifest.schema.json`, resolves every part by opaque
  digest reference and contains no submitted body, attachment or API secret.

This is bounded local interoperability evidence. It does not claim canonical
shared credential/policy/key management, PostgreSQL-backed SMTP submission or
outbound delivery, canonical cross-node streaming-upload references, global CAS
garbage collection, sustained load, or a complete production HA deployment.
