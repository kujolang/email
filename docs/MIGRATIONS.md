# Migration and upgrade plan

API, config, CLI, event and schema contracts have independent versions. Migrations must be monotonic, transactional where supported, restartable, explicitly recorded and compatible with rollback windows.

Before schema v1 is declared stable, add a migrations table and replace opportunistic `CREATE TABLE IF NOT EXISTS` setup. Interrupted-migration tests must preserve queued messages, suppressions and reputation. Rolling upgrades require mixed-version read compatibility and node drain semantics. These gates are incomplete.

