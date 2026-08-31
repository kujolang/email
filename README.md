# Kujo Email

Kujo-native, deterministic, agent-first email infrastructure foundation. This repository currently implements the safe local control/queue core and machine contracts; it is not production-ready and cannot send Internet mail.

## Quickstart

```bash
make check
make test
export KUJO_EMAIL_STATE_DIR=.email
export KUJO_EMAIL_NOW=2026-08-31T00:00:00Z
./bin/kujo-email init example.com
./bin/kujo-email dns plan --domain example.com
./bin/kujo-email doctor --domain example.com --deep
./bin/kujo-email send --from billing@example.com --to customer@example.net --kind transactional --subject Receipt --idempotency-key order-123
```

Machine output uses `dev.kujolang.email.cli.v1`. Marketing and subscription mail require both `--consent` and `--unsubscribe`. Suppression is checked before queue insertion. Unsuppression always fails without the future privileged audited admin path.

The canonical ecosystem diagnostics namespace is `kujo doctor email`; current project-local `doctor` output implements its readiness model pending integration into the Kujo Doctor profile framework.

See [production readiness](docs/PRODUCTION_READINESS.md), [architecture](docs/ARCHITECTURE.md), [security](docs/SECURITY.md), and [traceability](docs/TRACEABILITY.md).

