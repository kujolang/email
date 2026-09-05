# Canonical data model

Every new `MessageSubmission` carries a canonical request digest covering the
normalized envelope, content fields, policy fields, and attachment content
digests. The tenant/idempotency identity remains stable, but an exact replay is
accepted only when this digest matches; legacy rows without a digest fail closed.

Version 1 reserves stable identities for Tenant, Project, Domain, SendingIdentity, Message, Recipient, AttachmentRef, MessageAttempt, DeliveryRoute, QueueEntry, SMTPObservation, Bounce, Complaint, Suppression, Unsubscribe, IP, IPPool, ReputationSnapshot, ReputationSignal, WarmupState, DNSDesiredState, DNSObservation, DKIMKey, ProviderIntegration, Webhook, Event, Trace and AuditRecord.

The foundation persists Domain, MessageSubmission, Message, MessageBlob, UploadedBlob, InboundMessage, QueueEntry, MessageAttempt, Bounce, Complaint, Suppression, UnsubscribeLink, ReputationSnapshot, WarmupState, IPPool, IPPoolAddress, DKIMKey, ApiCredential, SMTPSpoolRecovery, ArtifactCollectionReceipt and Event in SQLite/WAL. Tenant IDs are present on security-relevant rows and event facts are append-only. MessageSubmission is the immutable tenant/idempotency parent and stores canonical sender, subject, Reply-To, headers, tags, metadata, schedule and authorized route/pool overrides. Message is a per-recipient delivery identity with To/CC/BCC category, stable ordinal, selected pool and independent queue/trace state. UploadedBlob binds an opaque upload to tenant, upload idempotency digest, private path, size/hash, expiry and its sole stable consuming submission; exact submission replay is allowed without enabling reuse elsewhere. MessageBlob stores mode-0600 text, HTML and decoded or uploaded attachment references with exact sizes and SHA-256; content is excluded from ordinary events and traces. Generated MIME bodies and signed SMTP DATA artifacts are private immutable files, and Message retains their hashes, sizes and DKIM identifiers for exact retry reuse. Terminal outbound content and normalized inbound/provider raw evidence become collection-eligible only after the configured retention window; active queue content and fresh provider observations remain retained, while hashes, normalized rows, events and traces survive deletion. ArtifactCollectionReceipt stores the non-content identity, path hash, content hash, size, reason, plan and deletion state so an interrupted filesystem/database boundary is explicitly reconcilable, including aged HTTP upload spools. HTTPSConnectionLease and HTTPSRateToken use unique service/IP/slot identities for atomic admission across isolated workers; active leases disappear on a clean close and crash residue expires at the session ceiling. HTTPSConnectionEvent is a bounded body-free admission fact, and HTTPSServiceControl persists RUNNING/DRAINING plan/apply state. ReputationSnapshot preserves domain/destination/message-kind dimensions, normalized metrics, all reason codes, derived limits, prior/next state and manual-release posture; WarmupState preserves the observed-health ceiling separately from policy ceiling. IPPool stores tenant-scoped domain/message-kind/criticality selectors, priority, state and timestamps separately from validated address rows. Bounce and Complaint preserve normalized report facts plus a content-derived evidence reference; complaint rows store only a recipient hash, and ingestion must bind it to a tenant-owned message before suppression. InboundMessage stores envelope/peer/hash/size/body-free MIME metadata and a mode-0600 raw evidence reference. Rejected transfer/charset input stores an empty raw path; quarantined content retains private evidence for privileged scanner/review workflows. SMTPSpoolRecovery stores only body-free reconciliation facts. UnsubscribeLink stores the message/tenant/recipient binding, public base URL and only a SHA-256 token hash. DKIMKey stores public material, fingerprint, selector state and a private-file reference. ApiCredential stores only a bcrypt hash, non-secret fingerprint, canonical scopes, tenant binding, expiry/revocation and usage metadata. Encryption-at-rest adapters remain explicit operational work.

`SigningKey` is the tenant/purpose/owner-scoped lifecycle record shared by
webhook and unsubscribe HMAC use. It stores state (`NEXT`, `ACTIVE`, `GRACE`,
or `RETIRED`), a private-file reference, SHA-256 fingerprint and lifecycle
timestamps; audit text is retained only for privileged retirement evidence.
`UnsubscribeConfig` stores the tenant HTTPS origin. `UnsubscribeLink` now also
stores the exact signing-key ID used at acceptance, so queued serialization is
recomputable after rotation. Legacy null key IDs are accepted only under the
explicit offline fixture gate.

`ProviderIntegration` stores the tenant/provider/domain association plus only
an owner-only credential-file reference and fingerprint. `ProviderReporterPolicy`
separately stores a tenant, provider, owned sending domain, exact inbound report
recipient, expected SMTP envelope sender, From domain, DKIM domain, trust basis,
dated primary-source reference and state. It contains no secret. Provider
reputation observations retain a normalized body-free document, freshness and
private raw-evidence reference; complaint rows identify the canonical provider
but retain only the recipient hash.

Inbound malware results are embedded as bounded body-free metadata in
`InboundMessage.mime_json` under the versioned
`dev.kujolang.email.malware-scan.v1` contract. The result contains only engine,
normalized outcome, effective policy, stable code and a bounded signature name;
it explicitly excludes message content and the private spool path. Immutable
`email.malware_scanned` and quarantine events retain the decision trail.

State changes must be transactional. Message submission identity is the stable hash of tenant plus idempotency key and is payload-bound by the canonical request digest. Queue state is separate from immutable events. PostgreSQL and blob backends must preserve these contracts.

The PostgreSQL coordination profile materializes migrations, exact active
configuration versions/digests, nodes, submissions, recipients, queue entries,
immutable events, shared suppressions, audit records, limit buckets and limit
decisions. Cluster HTTP acceptance validates the exact active configuration
version and digest and commits payload-bound idempotency, suppression and quota
gates, submission/recipient state, queue rows and accepted/queued events in one
transaction. Queue entries preserve tenant ID, destination group, configuration
identity, lease ownership, attempt state and only an opaque payload reference.
Raw bodies and attachments remain outside PostgreSQL in the bounded,
tenant-partitioned SHA-256 shared-filesystem CAS implemented by
`src/blob_store.kujo`; its manifest is schema-versioned and contains opaque blob
references rather than body content. SQLite migration 39 keeps the equivalent
single-node storage contract. Authenticated SMTP submission uses the same
cluster transaction and manifest contract after bounded MIME parsing. Outbound
workers lease PostgreSQL queue rows, validate the shared-CAS manifest and
node-local projection, persist the network execution boundary, and atomically
store normalized attempts, terminal or deferred recipient/queue state, events
and automatic hard-bounce suppression. PostgreSQL preserves the
submission-time IP-pool identifier. `ClusterControlSnapshot` is an immutable
version/digest-bound document containing canonical domains, scoped bcrypt
credentials, send-limit policies, DKIM public identities, relay credential
fingerprints and IP-pool definitions; raw API/SMTP secrets, relay credentials
and DKIM private keys are excluded. Node-local projections must hash exactly to
the active document, and node-local DKIM private material is verified
cryptographically before use. `ClusterBlobObject` records tenant, digest,
exact size, lifecycle state and collection generation. `ClusterBlobReference`
binds one manifest/body/attachment ordinal to its immutable submission and is
released only after every submission recipient is terminal and the retention
window expires. `ClusterBlobCollectionReceipt` survives the database/filesystem
boundary so interrupted deletion is safely reconcilable. Backup manifests are
canonical, hash-bound active-object inventories without message content or
local paths. `ClusterReputationSnapshot`, `ClusterReputationSignal`,
`ClusterWarmupState`, `ClusterProviderObservation` and `ClusterGuardDecision`
make schema-v6 dynamic delivery policy PostgreSQL-authoritative. Guard capacity
is reserved under a tenant/domain advisory lock before network execution and
released on every defer, result or recovery path. Schema v7 adds shared service
control generations, worker heartbeats, bounded connection/rate leases and
immutable service events. Schema v8 adds content-addressed feedback artifacts,
normalized bounce, complaint, DMARC and TLS report facts, one-click actions and
their atomic suppression/reputation effects. Production object storage and
sustained multi-node proof remain incomplete, so the complete
product is not yet production multi-node capable.

`SendLimitPolicy` is tenant-bound and selects tenant, credential, sending
domain or destination scope plus a bounded time window and recipient ceiling.
`SendLimitBucket` stores only the atomic window count and subject key.
`SendLimitDecision` is a body-free immutable allow/deny fact containing hashes
of the idempotency key and canonical request, destination-domain counts, stable
reason/evidence identifiers and no recipient local parts. SQLite reservations
start with an immediate write transaction so concurrent workers cannot both
pass the same remaining capacity. Cluster HTTP submission uses the same policy
definitions from an audited node snapshot and reserves shared PostgreSQL
buckets under advisory and row locks; idempotent replay is free in both
profiles. SQLite buckets retain 48 hours and decisions retain 90 days through
deterministic submission-time collection. Equivalent cluster retention remains
required.
