# Migration and upgrade plan

API, config, CLI, event and schema contracts have independent versions. Migrations must be monotonic, transactional where supported, restartable, explicitly recorded and compatible with rollback windows.

Migration 1, `durable-queue-attempts`, is recorded in `schema_migrations`. Startup compatibility checks add the message-body/hash and queue evidence columns to pre-migration databases without deleting queued state, and the new `message_attempts` table is additive.

Migration 2, `dkim-key-lifecycle`, adds selector state, public material/fingerprints, private-file references and rotation timestamps/audit reasons. It never places private key material in SQLite.

Before schema v1 is declared stable, replace the remaining opportunistic `CREATE TABLE IF NOT EXISTS` bootstrap with a fully ordered migration runner. Interrupted-migration tests must preserve queued messages, suppressions and reputation. Rolling upgrades require mixed-version read compatibility and node drain semantics. These gates are incomplete.
