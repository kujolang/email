# Canonical data model

Version 1 reserves stable identities for Tenant, Project, Domain, SendingIdentity, Message, Recipient, AttachmentRef, MessageAttempt, DeliveryRoute, QueueEntry, SMTPObservation, Bounce, Complaint, Suppression, Unsubscribe, IP, IPPool, ReputationSnapshot, ReputationSignal, WarmupState, DNSDesiredState, DNSObservation, DKIMKey, ProviderIntegration, Webhook, Event, Trace and AuditRecord.

The foundation persists Domain, Message, QueueEntry, Suppression and Event in SQLite/WAL. Tenant IDs are present on security-relevant rows. Event facts are append-only. Bodies and attachments are intentionally absent; the future blob interface must retain hashes/evidence refs after content expiry.

State changes must be transactional. Message submission identity is the stable hash of tenant plus idempotency key. Queue state is separate from immutable events. PostgreSQL and blob backends must preserve these contracts.

