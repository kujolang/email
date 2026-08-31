# Phase 04: Feedback, reputation and operations

## Goal
Implement bounce/complaint/unsubscribe/provider feedback, suppression enforcement, Guard/warmup/IP pools, metrics, operations and migration behavior.

## Read before starting
- MEGA_PROMPT.md
- agent/MASTER.md

## Scope
- R27–R34, R43–R52, R55, R59–R62, R66, R70–R72.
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
