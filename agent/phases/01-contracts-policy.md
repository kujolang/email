# Phase 01: Canonical models and deterministic policy

## Goal
Implement versioned models, event/error/CLI schemas, message-kind validation, suppression, retry, provider grouping, Guard and warmup pure logic.

## Read before starting
- MEGA_PROMPT.md
- agent/MASTER.md

## Scope
- R03–R06, R17, R21, R27–R38, R44–R51.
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
