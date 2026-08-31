# Phase 05: Hardening, scale and release evidence

## Goal
Run fuzz, hostile input, relay, auth, interoperability, deterministic, crash, load, multi-worker and agent usability gates; finish docs and readiness assessment.

## Read before starting
- MEGA_PROMPT.md
- agent/MASTER.md

## Scope
- R06, R10–R11, R16, R40, R53–R76.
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
