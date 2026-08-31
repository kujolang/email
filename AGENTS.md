# Kujo Email agent guide

Read `MEGA_PROMPT.md`, `agent/MASTER.md`, `docs/ARCHITECTURE.md`, `docs/SECURITY.md`, and `docs/TRACEABILITY.md` before changing behavior.

Kujo is the canonical implementation language. Protocol, policy, authentication, suppression, retries, reputation, and readiness are deterministic and fail closed. Local mode never opens external delivery. Do not claim standards or production readiness without linked evidence.

Canonical diagnostics are `kujo doctor email`; the external project exposes `kujo-email doctor` only as a compatibility request to the same Doctor model and does not define a second readiness contract.

Validate with `make check`, `make test`, `make eval`, and `make verify`. Use bounded Loop Engineering iterations and update `evidence/INDEX.md` and `docs/TRACEABILITY.md`.

Webhook production calls must retain `destination_policy: "deny_private"`, DNS pinning, redirect denial and a bounded response. Never weaken these for non-loopback destinations. Fixture HTTP is permitted only behind `KUJO_EMAIL_ALLOW_INSECURE_WEBHOOK_FIXTURE=1`; signatures and secret files remain mandatory.
