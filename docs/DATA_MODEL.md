# Canonical data model

Version 1 reserves stable identities for Tenant, Project, Domain, SendingIdentity, Message, Recipient, AttachmentRef, MessageAttempt, DeliveryRoute, QueueEntry, SMTPObservation, Bounce, Complaint, Suppression, Unsubscribe, IP, IPPool, ReputationSnapshot, ReputationSignal, WarmupState, DNSDesiredState, DNSObservation, DKIMKey, ProviderIntegration, Webhook, Event, Trace and AuditRecord.

The foundation persists Domain, Message, QueueEntry, MessageAttempt, Suppression, DKIMKey, ApiCredential and Event in SQLite/WAL. Tenant IDs are present on security-relevant rows. Event facts are append-only. DKIMKey stores public material, fingerprint, selector state and a private-file reference; the mode-0600 private key is never stored in the database. ApiCredential stores only a bcrypt hash, non-secret fingerprint, canonical scopes, tenant binding, expiry/revocation and usage metadata; its plaintext secret is emitted once to a private file. Bodies currently remain inline for the fixture transport; the future blob interface must separate large/sensitive content while retaining hashes/evidence refs after content expiry.

State changes must be transactional. Message submission identity is the stable hash of tenant plus idempotency key. Queue state is separate from immutable events. PostgreSQL and blob backends must preserve these contracts.
