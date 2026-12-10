# Kujo Email security hardening, December 9, 2026

Reviewed `kujolang/email` starting from `main` at
`d9552fcfaa831cc5a979e424e99acfd27ca5f727`. The implementation and test
checkpoint is `faca254`. Kujo 1.10.0 runs the CLI and network services.
SQLite and PostgreSQL provide state and coordination. Kennel packages the
preview. All use and testing in this pass stayed within disposable fixtures.

## Baseline and findings

Baseline `make check` and SMTP submission interoperability passed. A local
baseline `make test` reached the SQLite release fixtures and stopped on disk
exhaustion. Previous Linux CI passed on the starting revision. With umask
022, fresh CLI initialization produced a 0755 state directory and a 0644
database. The new result under the same caller umask is 0700 and 0600.

| ID | Priority | Finding and evidence | Remediation and status |
| --- | --- | --- | --- |
| H01 | P0 | SQLite initialization inherited permissive modes while holding private message and control data. | Guard the dedicated state root and SQLite paths and set a restrictive launcher umask. Migration tests cover modes and rejection of shared writable state. Fixed. |
| H02 | P0 | Credential lifecycle details preceded full-token verification. The SQLite verifier also accepted arbitrary parsed scope types at the membership check. | Check token identity first and deny malformed stored scopes. Credential tests run in both engines. Fixed. |
| H03 | P0 | SMTP submission cached authorization at AUTH, and SQLite suppression and replay decisions preceded the write lock. | Recheck authorization for acceptance and replay. Serialize SQLite checks with the write, and bind clustered submission to the active configuration. Submission tests verify revocation of existing authority. Fixed. |
| H04 | P0 | SMTP admission leases expired on the configured session length, while protocol handling used socket timeouts alone. | Carry the deadline through command, AUTH and DATA processing, abort partial spools, and retain leases during socket unwind. Concurrent SMTP tests cover deadline closure and lease cleanup. Fixed at protocol boundaries. |
| H05 | P0 | Matching inbound content allocated receipt IDs before taking the writer lock. | Allocate receipts inside the transaction on normal, MIME-terminal and DMARC-terminal paths. Concurrent normal deliveries with identical bytes receive distinct receipts. Fixed. |
| H06 | P1 | The native server TLS handshake uses socket timeouts. The protocol layer cannot enforce an absolute deadline inside that call. | Upstream runtime deadline and cancellation contract remains open. SignalBox `sig_1c5d8fb3-30eb-4357-91ee-9733d0d6785d`. |

## Coverage and compatibility

The source pass reviewed initialization and package inputs, credential and
tenant boundaries, HTTP and SMTP framing, SMTP state and persistence, DNS,
webhooks, storage, subprocess and output bounds, and SDK/MCP edges. It
compared the current behavior with architecture, security guidance, prior
evidence, and CI. Performance, token usage and dependencies were reviewed
for security-relevant bounds. No capacity benchmark or full dependency
advisory assessment was performed.

Existing schemas, endpoint shapes, configurations and file formats are
preserved. Use a dedicated state directory under a trusted parent and review
permissions on historical database copies independently. A revoked SMTP
session receives `535 5.7.8 SMTP_AUTH_SESSION_INVALID`. The HTTPS recovery
fixture now waits for the stored expiry, including the socket-close grace,
with its existing lease cleanup assertion.

## Verification and remaining work

Local focused checks, CI results, and any full-gate limitations are
recorded below. Public mail certification remains open under
[production readiness](../PRODUCTION_READINESS.md).

- [Linux CI](https://github.com/kujolang/email/actions/runs/48459263983)
  passed `make check test` and the clean Kennel install.
- Local `make check`, VM/interpreter credential tests, migrations and focused
  SMTP and HTTPS integration tests passed. The authenticated SMTP submission
  Eval case passed.
- Full local `make verify` stopped during the SQLite-backed integration suite
  with a disk I/O error on the low-space host. The separate concurrent SMTP
  Eval rerun reported SQLite disk-full. Full product Eval was therefore
  unverified for this revision.
