# PostgreSQL cluster blob lifecycle evidence

This evidence slice closes globally coordinated reference accounting,
terminal-retention collection and shared-content backup/restore for the
implemented shared-filesystem CAS profile without claiming a production object
store or full database disaster recovery.

`tests/postgres_cluster_blob_lifecycle.sh` uses an isolated real PostgreSQL
database and two submissions that share one content object. It proves:

- schema v5 records three exact objects and four immutable references;
- idempotent submission replay does not duplicate references;
- a CAS object published immediately before a simulated admission-process
  failure is discovered only after its bounded grace period;
- only terminal, retention-expired submission references are released;
- a shared object survives while any active submission still references it;
- plans are byte-identical between repeated runs and Kujo VM/interpreter;
- wrong plan hashes do not mutate state;
- a forced interruption after durable collection metadata is safely reconciled
  on the next exact-hash apply for both registered and orphaned objects;
- collection receipts retain digest, size and evidence identity without paths
  or content;
- backup takes one advisory-guarded active inventory, copies exact mode-0600
  objects, and writes a strict canonical manifest;
- simulated loss is restored from that manifest and every active PostgreSQL
  object is independently re-resolved by size and SHA-256;
- the final terminal submission releases the shared object and leaves no
  active reference or source object.

`tests/postgres_cluster_http.sh` independently holds the cluster content guard
while two real API nodes submit the same message. Both requests remain blocked
before CAS publication, then converge on one PostgreSQL acceptance with four
canonical manifest/body/attachment references after the guard releases. This
exercises the actual HTTP submission path rather than only lifecycle helpers.

Machine contracts are
`schemas/cluster-blob-lifecycle.schema.json` and
`schemas/cluster-blob-backup.schema.json`. Runtime implementation is split
between `src/cluster.kujo`, `src/cluster_blob_lifecycle.kujo`,
`src/blob_store.kujo`, and canonical submission wiring in `src/main.kujo`.

Focused Eval passes 5/5 in
`eval_results/postgres-cluster-blob-lifecycle/`. Muzzle run
`postgres-cluster-blob-lifecycle-1788619278749-0b63e32ca4ea48898ad741c347441f51`
completed with exit code 0 in 367,947 ms while retaining the full raw log
outside normal agent context.

Remaining boundaries are explicit: this does not certify NFS semantics, add an
S3-compatible adapter, back up PostgreSQL itself, or prove sustained
production multi-node load.
