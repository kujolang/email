# Phase 02: Submission and durable queue

## Goal
Implement crash-safe SQLite/WAL queue/event/trace/idempotency, scoped auth, HTTP and SMTP submission contracts, SDKs and MCP mapping.

## Read before starting
- MEGA_PROMPT.md
- agent/MASTER.md

## Scope
- R13, R15, R18–R21, R26–R28, R45–R50, R60–R62.
- Implement the smallest complete safe slice with deterministic tests and evidence.

## Out of scope
- Unproved production claims and unrelated UI/mailbox features.

## Implementation notes
- Inspect canonical sources and contracts.
- Update traceability, decisions, and handoff.

## Acceptance criteria
- [x] Requirements are mapped to source, test/Eval, and evidence.
- [x] Unsafe or incomplete behavior fails closed and is labeled.

## Suggested checks
- Run targeted Kujo tests.
- Run the relevant Eval suite and preserve logs/receipts.

## Handoff requirements
Update agent/HANDOFF.md and evidence/INDEX.md.
