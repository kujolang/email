# Agent contracts

All CLI output is a `dev.kujolang.email.cli.v1` envelope. HTTP output is a `dev.kujolang.email.api.v1` envelope with a request ID. Success is determined by `ok`, never prose. Readiness uses explicit state and reason code. Trace excludes message bodies.

SMTPUTF8 is not a supported capability in v1. Agents submit ASCII envelope
addresses. Machine submission rejects internationalized From, To, Cc, Bcc and
Reply-To values as `EMAIL_MESSAGE_SMTPUTF8_UNSUPPORTED` before persistence.
SMTP listeners never advertise `SMTPUTF8` and return
`SMTP_SMTPUTF8_UNSUPPORTED` with RFC 6531 `5.6.7` responses for internationalized
reverse or forward paths.

For authenticated submission, agents select STARTTLS explicitly or pass
`--implicit-tls`. The implicit profile defaults to port 465, performs TLS
before any SMTP greeting, and reports `transport: "implicit_tls"`; the
STARTTLS profile reports `transport: "starttls"`. Both require scoped AUTH.
Inbound profiles reject `--implicit-tls` rather than changing semantics.

Agents inspect schema state with `kujo email migration status` (or the local
`bin/kujo-email` equivalent) and validate `data` against
`schemas/migration-status.schema.json`. `CURRENT` requires exact contiguous
version/name history through version 41. Startup fails closed on a gap, renamed
entry or schema newer than the runtime; agents must not repair the migration
table directly.

Migration 40 adds a partial due-queue index and a tenant/event-cursor index.
It preserves version-39 CAS metadata. Stop services, back up state and upgrade
all single-node workers together. Older binaries reject version 40; rollback
requires restoring the matching older backup, never deleting migration rows.

Migration 41 adds audited quarantine-release authority. Follow the current
[upgrade and release contract](QUARANTINE_RELEASE.md); migration 40 is historical,
not the current startup target.

Agents inspect shared body storage through `blob-store status` and
`blob-store resolve`. Initialization is a deterministic plan followed by an
exact `--plan-hash --apply`. Results conform to
`schemas/blob-store.schema.json` and never contain the root, source path,
internal object path or content. References are tenant-bound
`blob:sha256:<digest>` values; possession of a reference does not authorize a
different tenant to resolve it.

Diagnostics use only `kujo doctor email --json` and the versioned `schemas/doctor-profile.schema.json` contract. Top-level `readiness` is one of `NOT_CONFIGURED`, `DNS_PENDING`, `NETWORK_BLOCKED`, `AUTH_INCOMPLETE`, `SECURITY_FAILED`, `REPUTATION_RISK`, `WARMING`, `READY`, `DEGRADED`, or `QUARANTINED`; `production_send_enabled` remains independently explicit. The profile opens existing state through Kujo's immutable read-only SQLite primitive, never initializes or migrates state, and forwards `--deep` without authorizing mutation or delivery. Agents must use check IDs and reason codes rather than rendered prose.

Send capacity is never inferred from a successful authentication. Every
submission is charged atomically against active credential, tenant,
sending-domain and per-destination recipient windows before queue insertion.
Agents handle HTTP `429` or SMTP `452 4.7.0` by reading
`EMAIL_SEND_LIMIT_EXCEEDED`, `scope_type`, `window_seconds`,
`retry_after_seconds` and `evidence_ref`; they must not parse prose or retry
earlier. Exact accepted idempotency replay is not charged. Local operators use
`limit list` and `limit decisions`; `limit set|remove` require a reviewed
`plan_hash`, `--apply` and a bounded audit reason.

Scopes are independent: `email:send:transactional`, `email:send:marketing`, `email:blob:write`, `email:message:read-own`, `email:domain:read`, `email:reputation:read`, `email:ip-pool:read`, `email:ip-pool:write`, `email:queue:read`, `email:events:read`, `email:suppression:check`, `email:suppression:remove`, `email:dns:read`, `email:dns:write`, `email:key:read`, `email:key:rotate`, `email:doctor:read`, `email:feedback:ingest`, `email:tenant:admin`.

DNS mutation, key rotation, suppression removal, feedback ingestion and tenant administration are blocked by default. HTTP bearer credentials enforce the same canonical scopes and tenant boundary for submission, blob upload, trace, suppression and bounded feedback ingestion. Blob authorization completes before body intake; ordinary output exposes only upload identity, exact size/hash, state, expiry and evidence reference. Feedback callers submit canonical base64 artifact requests for DSN, ARF, TLS-RPT or DMARC; tenant identity comes only from the credential, never request data. Lifecycle commands use plan/apply and audited revocation. The runnable loopback MCP adapter exposes scoped transactional submission, body-free trace and suppression checks through the same API models and tenant-bound credential; it reads the credential only from a bounded mode-0600 regular file. Its versioned manifest lists only implemented tools, and privileged tools remain absent rather than silently gaining authority. The public-capable HTTPS profile is native, bounded and disabled by default; finite receipts use `schemas/https-service.schema.json`, while drain/resume plans use `schemas/https-service-control.schema.json`. The webhook dispatcher follows the same pattern through `schemas/webhook-service.schema.json` and `schemas/webhook-service-control.schema.json`. In cluster mode, agents inspect schema-v7 service state through `cluster service status`; registration, heartbeat and admission require an active exact configuration digest, while control mutation requires the deterministic plan hash. `server control` projects the same PostgreSQL authority rather than parsing logs or trusting node-local SQLite. Provider-specific authentication adapters, broader MCP/control-plane endpoint coverage, live deployment and sustained cross-tenant adversarial load remain incomplete.

In cluster mode, `feedback list` projects schema-v8 PostgreSQL feedback
authority through `schemas/cluster-feedback-status.schema.json`. Normal output
contains normalized facts and opaque evidence references, never raw reports,
message bodies, storage paths or credentials.

`feedback ingest-inbound <inbound-id> --type dsn|arf|dmarc-failure` is the
machine contract for a report already accepted by Kujo SMTP. Tenant identity is
explicit, the source remains an opaque evidence reference, and
`origin_authentication` conforms to `schemas/feedback-origin.schema.json`.
Agents cannot supply or override the trusted SPF/DKIM/DMARC observation.

Webhook and unsubscribe signing-key changes are operator-only plan/apply CLI
operations under `email:key:rotate`; list results conform to
`schemas/signing-key.schema.json` and expose only stable IDs, states,
fingerprints and lifecycle timestamps. Agents never read or transport private
key files. Webhook receivers select `X-Kujo-Webhook-Key-Id` and may verify
`X-Kujo-Webhook-Signature-Previous` with
`X-Kujo-Webhook-Previous-Key-Id` during grace. Bulk-message agents do not
select keys: acceptance binds the tenant's sole active key to each recipient
link deterministically.

Outbound scheduling is an explicit opt-in service, not an implicit side effect
of submission. `server scheduler-service` emits
`dev.kujolang.email.scheduler-service.v1`; finite results validate against
`schemas/scheduler-service.schema.json`, worker summaries against
`schemas/scheduler-worker.schema.json`, and plan/apply pause/resume/drain output
against `schemas/scheduler-service-control.schema.json`. Agents inspect durable
worker state with `server control status --service-id scheduler:<name>` and use
`state`, `generation`, `processed`, `restarts`, `last_code`, and
`last_message_id` rather than process output or prose. The internal
`server scheduler-worker` command rejects direct invocation unless the
supervisor supplies its capability-scoped worker environment.

Internal cluster automation uses `cluster init|status|control|config|node|queue`
and validates command `data` against `schemas/cluster.schema.json`. PostgreSQL
credentials are accepted only through `--database-url-file` pointing to an
exact mode-0600 regular non-symlink file; URLs never appear in output. Agents
use `code`, node `state`, `config_version`, `config_digest`, lease identity and
event identity rather than parsing prose. A `DRAINING` or stale node cannot
claim work, a config mismatch fails closed, and
`EMAIL_CLUSTER_AMBIGUOUS_EXECUTION_INTERRUPTED` requires privileged review.

In cluster mode, `reputation`, `reputation evaluate`, `reputation
evaluate-observed`, `warmup status` and `warmup evaluate` use PostgreSQL schema
v6. Agents validate status `data` against
`schemas/cluster-reputation-status.schema.json` or
`schemas/cluster-warmup-status.schema.json` and consume `authority`, `state`,
`reason_code`, `allowed`, ceilings and evidence references. They must not infer
capacity from node-local SQLite. A scheduler lease is not network authority:
only a durable allowed guard decision reserves capacity, while denial requires
deterministic pre-network deferral.
`cluster control publish` is the canonical production plan/apply operation. It
builds the document validated by `schemas/cluster-control-snapshot.schema.json`,
returns only digest/counts and never emits credential hashes or key material.
`cluster control status` loads an exact active version/digest and likewise emits
only counts. When the six cluster environment references documented in
`docs/OPERATIONS.md` are present, canonical HTTP submission, trace, queue status
and suppression routes use PostgreSQL and shared CAS. Agents receive the same
API schemas and reason codes and never need to inspect manifest contents. A
configuration version without its exact active control snapshot fails closed.
Production nodes cannot opt out of authority: local domain, credential,
send-policy, DKIM identity, relay credential fingerprint or IP-pool drift blocks
API, SMTP and scheduler work. Authenticated SMTP submission uses the same
cluster acceptance contract, and outbound nodes use canonical PostgreSQL
leases/results plus shared-CAS materialization.

`server spool-recover --now-epoch <epoch> --min-age-seconds <seconds>` is read-only and returns `schemas/smtp-spool-recovery.schema.json`: a canonical ordered action list, cutoff and plan hash. `--apply` is required to quarantine old unreferenced files. Ordinary plans do not create recovery rows or move files. Apply receipts expose identifiers, size, SHA-256 and evidence references but never message content. `BLOCKED` actions fail the entire plan; agents must not parse filenames or delete spool files directly.

`artifact collect --now-epoch <epoch>` is read-only and returns
`schemas/artifact-collection.schema.json`. An agent must pass the returned exact
`--plan-hash` together with `--apply`; changing time or policy invalidates the
plan. Active content is retained. Terminal blob/MIME/wire, expired available
uploads and aged interrupted HTTP upload spools and other expired orphan
actions are bounded and ordered; symlinks, unsafe files and reference conflicts
block mutation. Receipts exclude paths and content. `RECONCILE` means a prior
apply crossed the unlink boundary and needs an explicit metadata-only apply.
