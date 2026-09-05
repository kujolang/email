# S3-compatible object-storage evidence

This slice replaces the cluster profile's filesystem-only content dependency
with a Kujo-native S3-compatible adapter. `src/s3_store.kujo` implements bounded
AWS Signature Version 4 requests, tenant-hashed content-addressed keys, streaming
PUT/GET, private exact-hash cache validation, DELETE, remote readiness and
bounded deterministic ListObjectsV2 pagination. Production configuration
requires HTTPS, DNS pinning, redirect refusal and a per-request private-network
deny policy. Config and credentials must be separate exact-mode-0600 files;
public receipts contain fingerprints and request hashes, never endpoints,
paths, credentials or bodies.

`tests/s3_store_integration.sh` uses an independent Python standard-library
server to verify SigV4, streaming round trips, cross-tenant denial, deletion,
private cache modes, config/credential mode and symlink denial, remote-content
tamper rejection with poisoned-cache cleanup, secret redaction and a
1,001-object two-page inventory.
`tests/postgres_cluster_s3_blob_lifecycle.sh` proves deterministic PostgreSQL
plans, pre-admission orphan collection, registered-object retention/deletion,
active-feedback retention, S3-to-filesystem backup, injected remote loss and
verified filesystem-to-S3 restore. The existing filesystem-CAS lifecycle suite
remains a regression gate.

Kujo core commit `0d692c1` adds strict per-request timeout,
destination-policy, DNS-pinning and redirect options to streaming file HTTP
operations, plus mode-0600 atomic downloads. Rust unit and VM/interpreter
security-boundary tests cover the primitive. The affected tests and formatting
gate pass. The complete Kujo suite reached an unrelated Docgen external-link
test that also fails at the clean `fe68318` baseline; it is not attributed to
this capability change.

Muzzle run
`s3-object-store-1788638184967-5c2db70cc7c4489ebe68f80e4db89610`
completed successfully in 61,222 ms. Its content-free checked-in receipt is
`muzzle-result.json`; the full log and report remain in Muzzle's ignored local
directories.

Eval suite `eval.s3-object-store.json` passed 7/7 gates in 60,908 ms. The
machine summary and report are preserved under `eval_results/s3-object-store/`.

Live external-service validation is not claimed by this offline fixture. A
release environment must still run the same contracts against its selected S3
service over public HTTPS, verify provider-side encryption/versioning/lifecycle
policy and retain those receipts. This adapter does not bundle an S3 service or
SDK and introduces no new Email runtime dependency.

Configuration and credential reads are path-based. Operators must keep their
parent directories service-owned and non-writable by peers to prevent a
check/read race until Kujo exposes a descriptor-bound private-file read. Remote
inventory is bounded to known tenant identifiers from authoritative state. It
finds pre-admission objects for known tenants, but an unknown tenant hash cannot
be reversed; production admission must therefore require an existing tenant
and bucket monitoring must flag unexpected tenant-hash prefixes.
