# Phase 03: Protocol data plane

## Goal
Implement bounded SMTP state machines, TLS integration, DNS plan/verify/adapters, direct/relay delivery, inbound MIME/routes/webhooks and Doctor gates.

## Read before starting
- MEGA_PROMPT.md
- agent/MASTER.md

## Scope
- R16, R22–R26, R35–R43, R52, R64–R69.
- Implement the smallest complete safe slice with deterministic tests and evidence.

## Out of scope
- Unproved production claims and unrelated UI/mailbox features.

## Implementation notes
- Inspect canonical sources and contracts.
- Update traceability, decisions, and handoff.

## Acceptance criteria
- [ ] Requirements are mapped to source, test/Eval, and evidence.
- [ ] Unsafe or incomplete behavior fails closed and is labeled.

## Suggested checks
- Run targeted Kujo tests.
- Run the relevant Eval suite and preserve logs/receipts.

## Handoff requirements
Update agent/HANDOFF.md and evidence/INDEX.md.
