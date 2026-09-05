# Migration and upgrade plan

API, config, CLI, event and schema contracts have independent versions. Migrations must be monotonic, transactional where supported, restartable, explicitly recorded and compatible with rollback windows.

Migration 1, `durable-queue-attempts`, is recorded in `schema_migrations`. Startup compatibility checks add the message-body/hash and queue evidence columns to pre-migration databases without deleting queued state, and the new `message_attempts` table is additive.

Migration 2, `dkim-key-lifecycle`, adds selector state, public material/fingerprints, private-file references and rotation timestamps/audit reasons. It never places private key material in SQLite.

Migration 3, `scoped-api-credentials`, adds tenant-bound credential identifiers, bcrypt hashes, scopes, non-secret fingerprints, expiry/revocation metadata and last-used timestamps. Plaintext credentials are never stored in SQLite.

Migration 7, `ip-pools-and-policy-assignment`, adds stable tenant-scoped pool identities and separate validated address rows. Pool assignment updates selectors in place and preserves the pool identity and evidence history.

Migration 8, `message-ip-pool-selection`, adds the immutable selected pool identity to accepted message metadata so queue, trace and future transport workers share one routing decision.

Migration 16, `ip-pool-source-verification`, records a local bind proof plus fail-closed IP scope classification for each source address. Existing addresses migrate unverified and cannot satisfy a production direct-delivery gate until explicitly verified.

Migration 17, `fail-closed-open-relay-readiness`, resets legacy optimistic open-relay flags once and makes new domains unsafe until an independent negative-relay check records evidence.

Migration 21, `signed-external-open-relay-readiness`, adds pinned probe keys,
bounded idempotent challenges, immutable signed receipts and domain receipt
freshness columns. It resets all legacy relay-safe values once. Existing
domains remain unsafe until a fresh exact-bound external receipt is verified;
expired or missing evidence cannot satisfy Doctor or live delivery.

Migration 22, `bounded-concurrent-smtp-services`, adds expiring active
connection leases and retained one-hour admission observations keyed by
service and socket-derived peer IP. Clean connections remove their leases;
crashed workers leave only bounded leases that expire after the configured
maximum session window. The migration does not enable a listener;
`KUJO_EMAIL_ENABLE_SMTP_SERVICE=1` remains an explicit operator gate.

Migration 23, `streamed-smtp-spool-recovery`, adds body-free recovery records
for old unreferenced temporary or published SMTP spools. A row moves from
`PLANNED` to `QUARANTINED` only after same-filesystem rename, private-mode/size
verification and SHA-256 calculation. Startup does not silently delete files.
If a process stops after rename but before the database update, the next
read-only plan reports the pending reconciliation and explicit apply completes
it. Existing referenced inbound/submission evidence is never selected.

Migration 18, `dmarc-aggregate-reports`, adds immutable tenant-bound report summaries and normalized per-source records. Raw XML is stored separately as mode-0600 evidence; ordinary list and ingestion receipts remain raw-content-free.

Migration 19, `destination-reputation-signal-ledger`, adds immutable, deduplicated reputation facts keyed by tenant, sending domain, destination group and message kind. Delivery attempts, permanent DSNs, ARF complaints and DMARC failures from explicitly configured source IPs feed bounded observed-window evaluation without changing existing snapshot contracts.

Migration 20, `bounded-compressed-dmarc-reports`, records the original artifact hash, input format and safe ZIP entry name alongside the normalized XML hash. Existing rows remain compatible as uncompressed XML; migration never rewrites or deletes report evidence.

Migration 27, `rfc9990-rfc9991-report-interoperability`, adds immutable tenant-bound RFC 9991 failure-report summaries and upgrades new aggregate normalization to the RFC 9990 v2 contract. Existing earlier-shape rows remain immutable historical facts.

Migration 28, `submission-idempotency-payload-binding`, adds the canonical
request digest to each parent submission. New exact replays must match it;
legacy rows with no reconstructable digest fail closed instead of accepting an
unproven replay. The same slice adds parent submissions, per-recipient message
identities, private message blobs and immutable wire metadata additively.

Migration 29, `retained-message-artifact-lifecycle`, adds MIME artifact
metadata, blob/wire deletion timestamps and durable body-free collection
receipts. Existing content remains `RETAINED`; migration never deletes files.
Only a later exact-hash `artifact collect --apply` can transition terminal
outbound content after its retention window. Receipt state makes a process stop
between unlink and metadata update restartable without losing hashes, queue
history, events or trace evidence.

Migration 30, `bounded-streaming-http-blob-uploads`, adds tenant- and
idempotency-bound uploaded blob metadata, exact size/hash, private path,
availability/consumption state, stable submission binding and expiry. It does
not rewrite existing inline attachment blobs. HTTP upload spools are private
filesystem artifacts rather than database rows until atomic no-replace
publication succeeds; aged interruption residue is handled by the existing
exact-plan lifecycle collector.

Migration 31, `bounded-concurrent-public-https-service`, adds unique-slot
per-IP active leases and minute tokens, bounded body-free connection admission
events and durable RUNNING/DRAINING controls. It does not enable or bind a
listener; `KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1` remains mandatory. A clean close
removes its active lease, while a killed process leaves a lease that becomes
eligible for deterministic deletion only after the configured session expiry.
The migration is additive and does not change canonical API resources.

Migration 9, `normalized-feedback-ingestion`, adds immutable normalized Bounce and Complaint rows. Complaint rows retain the recipient hash rather than a plaintext address; suppression resolves the address only through the tenant-bound original message.

Migration 33, `ordered-restartable-migration-runner`, replaces per-startup
application-table bootstrap with exact contiguous history validation and a
single transactional upgrade boundary. The migration metadata table is the
only bootstrap table created before history inspection. Gaps, renamed entries
and newer schemas fail closed. A pending upgrade acquires `BEGIN IMMEDIATE`,
rechecks history after the lock, applies compatibility work, stamps the version
and commits atomically. A double-gated test interruption before the stamp rolls
back; restart completes exactly once. Two concurrent starters serialize, and a
minimal legacy Kujo reader produces identical VM/interpreter views after the
upgrade. `migration status` is deterministic and validates against
`schemas/migration-status.schema.json`.

These tests preserve queued messages, suppressions and reputation snapshots
for the SQLite profile. Existing service drain/resume contracts cover
single-node binary replacement. PostgreSQL migration coordination, true
multi-node rolling upgrades and rollback across a destructive future migration
remain part of the separate multi-node storage/HA gate.

Migration 34, `deterministic-dns-plan-apply-receipts`, adds immutable,
plan-bound DNS provider receipts without changing message or queue state.

Migration 35, `managed-signing-key-lifecycle`, adds tenant-bound managed
signing keys for webhooks and one-click unsubscribe, tenant unsubscribe origin
configuration, and the immutable signing-key reference on each unsubscribe
link. Existing webhook secret references are imported as active managed keys;
secret bytes are neither copied nor emitted. The entire migration, import and
version stamp share the ordered `BEGIN IMMEDIATE` transaction. Fault evidence
proves rollback removes the new tables and preserves queue, suppression and
reputation state; restart imports the legacy webhook key exactly once.

Migration 36, `rfc5322-case-preserving-addresses`, records the external
contract change from whole-address lowercasing to preservation of the RFC 5321
local part with canonical lowercase domains. It does not rewrite historical
rows because their original local-part case cannot be recovered. New
submissions, suppression identities, unsubscribe capabilities and all three
SDKs use the same exact case-preserving contract. The ordered runner installs
its busy handler before database pragmas and uses a bounded 60-second window so
two real processes can serialize a compatibility migration before rechecking
the exact history.

Migration 37, `provider-feedback-origin-policies`, adds tenant/domain-scoped
Yahoo CFL and Microsoft JMRP reporter policies. Policies contain exact public
or operator-pinned envelope, From, DKIM and recipient identities and no secret
material. The table and version stamp share the locked migration transaction,
so interruption cannot expose an unstamped trust policy.

Migration 38, `deterministic-abuse-send-limits`, adds the singleton SQLite
reservation lock, tenant-scoped policies, per-subject/window buckets and
body-free immutable decisions. Existing tenants, domains and credentials are
seeded with the versioned conservative baseline in the same immediate
transaction as the version stamp. Interrupted migration therefore exposes
neither a partially seeded policy set nor a false current schema version.

Migration 39, `shared-content-addressed-message-blobs`, adds an explicit
storage backend and opaque content reference to every message blob. It rebuilds
the leaf table transactionally to remove the former unique-path constraint:
two immutable submission rows may now reference the same tenant-partitioned
CAS object without duplicating content. Existing private files are labeled
`local-private` and receive a deterministic `blob:sha256:` reference. A failed
rebuild rolls back the table and version stamp together.
