# Verified PostgreSQL TLS evidence

Date: 2026-09-05

This slice closes the generic Kujo capability gap at Kujo commit `985454b` for authenticated PostgreSQL
transport without moving Email database logic into Rust. Kujo core exposes
`db_connect_postgres_tls(connection_string, ca_pem)` behind the existing
database capability. The primitive accepts at most 8 KiB of connection data
and 1 MiB of public CA PEM, requires an explicit TCP host and non-empty
certificate set, forces PostgreSQL TLS, sets TLS 1.2 as the minimum, trusts only
the supplied bundle, and enables peer-chain and hostname verification. Its failure strings do not include driver
diagnostics or caller material.

`kujo/tests/postgres_tls.sh` creates an isolated independent PostgreSQL server
and ephemeral CA/server certificate. It proves a query in VM and interpreter
modes, including when the input URL requests `sslmode=disable`, then proves
that hostname mismatch, an unrelated CA and a plaintext server fail. Password
markers are asserted absent from failures.

`email/tests/postgres_cluster_tls.sh` proves Email's cluster adapter in both
runtimes, the public `--database-ca-file` CLI path, mode-0600 CA enforcement,
missing/wrong CA failure, hostname mismatch failure, deterministic reason codes,
and absence of URLs, passwords, CA text and local paths in machine output.
`tests/postgres_cluster.sh` retains plaintext only for a loopback fixture that
must set both `KUJO_EMAIL_ENV=test` and
`KUJO_EMAIL_ALLOW_INSECURE_LOCAL_POSTGRES_FIXTURE=1`.

Focused gates:

```text
KUJO=../kujo/target/debug/kujo ../kujo/tests/postgres_tls.sh
KUJO=../kujo/target/debug/kujo tests/postgres_cluster_tls.sh
KUJO=../kujo/target/debug/kujo tests/postgres_cluster.sh
KUJO_BIN=../kujo/target/debug/kujo ../spec/scripts/spec validate specs/email-v1.spec.json --strict --json
```

Muzzle preserves the full `postgres-cluster` workflow log and report as
`postgres-cluster-1788578986692-aad9e16f82c842a2bff4db5cc85bf1ab`.
Eval uses
`eval.postgres-tls.json`; its generated artifacts are stored under
`eval_results/postgres-tls/`.

This evidence proves the database transport boundary. It does not prove
end-to-end PostgreSQL service metadata adoption, least-privilege database role
provisioning, global CAS retention or multi-node throughput.
