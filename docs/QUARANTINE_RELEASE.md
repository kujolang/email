# Authorized reputation quarantine release v1

Status: CLI and Kujo module implemented; final verification pending. This document
does not authorize releasing any real domain or bypassing production gates.

The privileged `reputation release` operation resets one authenticated tenant's
domain across all destination and message-kind scopes. A domain-wide reset is
explicit: a narrower release cannot silently override a broader quarantine.
Suppression, inbound quarantine, ambiguous SMTP attempts and queued-message
terminal states are separate authorities and remain unchanged.

## Authority and approval

Require the dedicated `email:reputation:release` credential scope. Neither read,
send nor general tenant-admin credentials implicitly grant it. Read credentials
from a bounded mode-0600 regular file, never a secret command argument. Derive
the tenant and actor from authentication and reject a different requested tenant.
Recheck expiry, revocation, active control identity and domain ownership while
holding the mutation transaction. PostgreSQL uses its current control snapshot;
node-local credentials cannot authorize a cluster release.

Planning is read-only and produces a versioned, body-free envelope. The plan
binds tenant, domain, actor, credential/control identity, audit reason, evidence
reference, idempotency key, expiry, current reputation facts and the exact reset
limits. Apply requires its exact SHA-256 hash and fresh authentication. Plans
expire within fifteen minutes using the actual service clock. Changed facts,
ownership or credentials invalidate approval. Fixture clocks cannot authorize
production mutation.

## Atomic state and replay

Under SQLite BEGIN IMMEDIATE or the existing PostgreSQL tenant/domain advisory
lock, record an immutable release receipt and explicit coverage of the prior
snapshots. Preserve the original snapshots and signals. Readers disregard only
snapshots named by an authorized release; later quarantine always binds,
including timestamp ties, backward clocks and cross-scope records. Covering old
healthy records also prevents a legacy bypass from overriding the new limits.

The same transaction writes an audit event, creates the new global NEW snapshot
with ten messages/hour and one concurrent delivery, and resets warmup to ten
messages/hour with zero healthy windows. Existing configured limits, suppression,
authentication, provider policy and delivery guards still apply. PostgreSQL
warmup writes share the release domain lock and reject an evaluation whose
prior ceiling differs from current state (`EMAIL_CLUSTER_WARMUP_PLAN_STALE`);
retry by reading current state and evaluating again. SQLite evaluates and
persists warmup within one immediate transaction. Normal warmup
requires its existing health criteria before increasing the reset ceiling.

An identical completed idempotency key returns the original receipt after
current authentication, without releasing anything again. Reuse with changed
request fields is a conflict. A new quarantine after release remains binding
even when the old release is replayed. Errors roll back coverage, snapshot,
warmup, receipt and audit together. A process crash cannot leave half a release.

## Bounds and compatibility

Bound reason and evidence lengths, input types, plan lifetime, history reads and
output bytes. Exceeding a history bound fails explicitly; never release only an
unannounced subset. Return counts, hashes, IDs and evidence references rather
than snapshot arrays, bodies, raw provider data, secrets or local paths.

Use additive versioned contracts and explicit migrations for release authority.
SQLite migration 41 rejects older readers through the existing migration gate.
PostgreSQL migration 9 adds two authority tables. Stop and drain all cluster
nodes before upgrading; mixed PostgreSQL binary versions are unsupported because
older PostgreSQL initializers do not enforce a maximum version. Back up first.
Restore schema-8 archives with the matching schema-8 binary into an empty
database, then upgrade to schema 9 before starting nodes. New schema-9 archives
include all 40 tables, including release receipts and coverage; do not downgrade
or discard these tables. Both manifest versions remain schema-valid, while the
restoring binary must match the archive's database version.

This initial privileged operator surface is CLI and the exported Kujo module.
The exported function owns its transaction and requires an idle connection.
Nested calls fail without rolling back or committing the caller's transaction.
It adds no HTTP endpoint, SDK transport method or MCP tool. The new
`email.reputation_released` event is persisted atomically for audit and event
inspection; it is not dispatched through existing webhook subscriptions.

## Required proof

Both runtimes and both storage authorities must cover: read-only plans; valid
release; wrong scope/tenant/secret; revoked and expired credentials; stale hash;
expired plan; changed control identity; replay and conflicting reuse; concurrent
release/quarantine; same-second and backward-clock quarantine; failed transaction
and crash recovery; unchanged suppression/ambiguous-send state; post-release
rate/concurrency/warmup limits; migration rollback and backup restoration.
Validate actual emitted schemas and bounded output, then rerun affected full
verification and the configured engineering gates before marking implemented.
