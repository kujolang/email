# Kujo Email agent guide

Read `MEGA_PROMPT.md`, `agent/MASTER.md`, `docs/ARCHITECTURE.md`, `docs/SECURITY.md`, and `docs/TRACEABILITY.md` before changing behavior.

Kujo is the canonical implementation language. Protocol, policy, authentication, suppression, retries, reputation, and readiness are deterministic and fail closed. Local mode never opens external delivery. Do not claim standards or production readiness without linked evidence.

Canonical diagnostics are `kujo doctor email`; `kujo-email doctor` is deliberately unsupported. Do not introduce a second readiness contract.

Append `--compact` to Email CLI commands for one-line JSON with the same fields and schemas. Preserve detailed evidence under Muzzle. Kujo `has_key` and string `contains` return integer 0/1: test absence with `== 0`, not `== false`. Array `contains` returns a Boolean.

Validate with `make check`, `make test`, `make eval`, and `make verify`. Use bounded Loop Engineering iterations and update `evidence/INDEX.md` and `docs/TRACEABILITY.md`.

See `docs/VERIFICATION.md` for cold native-fuzz setup, focused checks and evidence renewal. Keep compilation outside the timed Eval campaign when preparing a cold cache; do not skip the fuzz gate or increase its deadline.

Run verification from the checkout being tested. The launcher exports its selected entry path so service children use the same implementation; older launchers inferred worker paths from the caller's directory. Pin runtime source when fuzzing while sibling work is in progress.

Webhook production calls must retain `destination_policy: "deny_private"`, DNS pinning, redirect denial and a bounded response. Never weaken these for non-loopback destinations. Fixture HTTP is permitted only behind `KUJO_EMAIL_ALLOW_INSECURE_WEBHOOK_FIXTURE=1`; signatures and secret files remain mandatory.
