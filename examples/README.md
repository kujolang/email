# Runnable offline examples

Every example uses deterministic fixtures and disables live delivery. Discover
the stable scenario names with `./examples/run-example.sh --list`, inspect the
exact command with `./examples/run-example.sh --dry-run <scenario>`, then run it.

| Scenario | What it proves |
|---|---|
| `transactional-send` | HTTP/SDK submission, DKIM-signed wire and body-free trace |
| `smtp-submission` | authenticated implicit-TLS application submission |
| `inbound-parse` | hostile SMTP intake, bounded MIME parsing and quarantine policy |
| `marketing-unsubscribe` | typed marketing policy, automatic one-click link and suppression |
| `hard-bounce` | bounce normalization, suppression and second-send rejection |
| `complaint` | authenticated complaint, suppression and reputation signal |
| `reputation-throttling` | destination deferrals lower the scoped concurrency ceiling |
| `relay-fallback` | direct failure selects the configured relay without duplicate delivery |
| `dkim-rotation` | publish, fixture-verify, activate, grace and audited retirement |
| `agent-workflow` | scoped MCP discovery, readiness, send, trace and non-disclosure |

These examples intentionally reuse the independently asserted acceptance
fixtures instead of maintaining weaker demonstration-only protocol paths. Some
take several minutes because they launch real loopback SMTP/TLS/API processes.
Live Internet delivery always requires the separate operator checklist and
cannot be enabled by this runner.
