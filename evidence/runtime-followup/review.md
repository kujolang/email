# Manual review scope — 2026-09-06

This is a source and contract review with targeted reproductions, regression
tests and independent protocol oracles. It is not a formal proof that the
repository contains no defects. The user excluded the deep-security-scan
workflow; no result from that workflow is claimed.

| Boundary inspected | Review focus | Verification entry points |
|---|---|---|
| Runtime imports and callbacks | Captured values, globals, async results, errors, capabilities, recursion, caller environment restoration | Kujo `tests/imported_vm_callback.rs`, library/security/parity suites |
| Submission, credentials and tenant authority | Canonical kind validation, scope checks, revocation/expiry, suppression before admission, mutation leases, body-free projections | Credential, HTTPS, tenant-isolation, SDK and MCP tests in `make test` / product Eval |
| SQLite and PostgreSQL queues | Atomic events and transitions, lease ownership, crash phase, migration rollback, advisory locks, stale-worker fencing | Migration, cluster queue, scheduler, service authority and crash/DR fixtures |
| DNS plan/apply | Provider identifiers, deterministic observations, destructive ownership, target-bound approval and receipt replay | `dns_provider_test.kujo`, `dns_provider_integration.sh`; RF-01–03 |
| SMTP and route outcomes | Command phase versus reply class, final acceptance, post-DATA ambiguity, fallback, TLS/source binding, relay authorization | `routing_test.kujo`, independent `routing_acceptance_interop.py`, SMTP/direct/relay negatives; RF-06 |
| SPF, DKIM and DMARC | DNS/recursion bounds, alignment, key limits, signed-header selection, canonicalization, rejection policy | Authentication tests, inbound fixtures, OpenSSL oversigning oracle; RF-09 |
| IMF, MIME and compressed reports | Byte limits, multipart recursion/counts, filename rejection, bounded file ranges, decode ceilings, bounded XML | IMF/MIME independent fixtures, protocol corpus, native gzip/ZIP fuzz; RF-04/07 |
| Feedback and policy | Reporter identity, immutable replay, suppression mutations, tenant/domain snapshots, bounded provider observations | Feedback authority, provider reporter, reputation and warmup fixtures |
| Webhook and unsubscribe | Signatures, replay/idempotency, destination pinning, redirects, private-address denial, retry and secret projections | Webhook/unsubscribe and adversarial suites |
| Filesystem/S3 and DR | Tenant hash namespaces, byte identity, retention references, orphan collection, private service/credential files, restore identity | Blob/S3/cluster lifecycle and database DR fixtures; RF-07/08 |
| Operations and agent surfaces | Pause/drain/recovery, supervision policy, read-only Doctor, cursor bounds, raw-evidence separation, compact schema identity | Service/systemd contracts, MCP/API negatives, compact byte-budget checks |

The sink inventory is retained locally at
`.muzzle/reports/followup-sensitive-sinks.txt`. It is a navigation aid, not a
substitute for call-site review. Internal credential/request objects may contain
secrets; the public projection and exception paths must continue to omit them.
Detailed MIME trees and provider observations are bounded but can still be
large; the two compact fixture budgets do not assert a global response ceiling.

The review produced RF-01–09 in the findings ledger. A proposed case-folded
message-kind bypass was rejected after tracing normalization before admission.
All accepted behavior changes retain deterministic decisions and existing
fail-closed production gates. Final execution status belongs in the receipt;
listing a suite here does not assert it passed in this run.

## Standards checks and limits

[RFC 6376 section 3.5](https://www.rfc-editor.org/rfc/rfc6376.html#section-3.5)
was checked on 2026-09-06. Absent fields listed in `h=` contribute no bytes;
another DKIM signature may be included, while the signature currently being
verified is excluded. The new OpenSSL oracle proves valid absence and detects
later insertion, including duplicate Subject fields, in both engines.

[RFC 5321](https://www.rfc-editor.org/rfc/rfc5321.html) was consulted for SMTP
acceptance sequencing. The transport result must identify final message
acceptance; a generic positive reply from an earlier command is insufficient.

[RFC 9991 section 4](https://www.rfc-editor.org/rfc/rfc9991.html#section-4)
was checked on 2026-09-06 against the DMARC failure-report fixture. The May
2026 specification defines the updated report fields, including required
Identity-Alignment. The corrected ingestion test checks the persisted report
contract rather than expecting an internal parser success code in CLI output.

The [dated provider follow-up](../../docs/PROVIDER_REQUIREMENTS_2026-09-06.md)
records Google and Microsoft Support checks and Yahoo's cached official text.
The Microsoft threshold wording is corrected; direct Yahoo refresh returned
HTTP 429. No comprehensive provider API/enrollment certification is claimed.
Operators must recheck primary requirements at certification time. No
enrollment, public DNS, provider credential or live Internet-delivery evidence
was obtained.
