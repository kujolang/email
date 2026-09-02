# Context

- objective: Implement deterministic outbound 7bit/8bit classification, explicit BODY parameters and fail-closed 8BITMIME capability negotiation before MAIL FROM.
- git_head: b00cb6a
- changed_files:
  - .loop-engineering/loop.yml
  - README.md
  - docs/OPERATIONS.md
  - docs/RFC_MATRIX.md
  - docs/SECURITY.md
  - src/main.kujo
  - src/smtp.kujo
  - tests/smtp_fixture.py
  - tests/smtp_interop.sh
  - tests/smtp_test.kujo
- checklist_classification: checklist.tsv
