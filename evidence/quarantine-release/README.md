# Quarantine-release acceptance evidence

Local acceptance passes at Email `5bd0179`: uninterrupted `make verify`,
142/142 Eval with zero failures/skips, PackWrite and strict product Spec.
`acceptance.json` binds the verified inputs and component evidence; the final
configured gate verdict is in [Loop Engineering](../../.loop-engineering/SUMMARY.md).
The [continuation audit](../../docs/audits/quarantine-release-continuation.md)
records the implementation, failed attempts and exact runtime provenance.
The [production assessment](../../docs/PRODUCTION_READINESS.md) remains authoritative
for the incomplete external gates.

## Retained component receipts

- `baseline-eval-summary.json`: the failing baseline, 140 passed and two failed.
  Missing Cargo/Rustup PATH and a live-DNS-dependent performance fixture were
  corrected; this file is not a passing acceptance receipt.
- `performance.json`: eight HTTPS and eight SMTP messages, concurrency two,
  zero errors. Executed September 12 on the existing six-CPU Linux VM; its
  September 5 timestamp is the fixed fixture clock. No paired performance
  improvement or production-capacity claim follows from this measurement.
- `runtime-fuzz.json`: the separately pushed Kujo smoke campaign, five native
  targets at 20 seconds configured each, with source and lock hashes. Paths
  inside this receipt are relative to the sibling Kujo repository or its VM.
- `workcell-integrity.json`: integrity verification for the updated isolated
  workload, run `wc-dc6da3bf792749cda5b332a36cc739de`. Full preserved evidence is
  under its referenced ignored Muzzle directory; do not publish raw logs or
  interpret this receipt as external-provider certification.

## Evidence maintenance

The final acceptance gate is `python3 tests/quarantine_release_evidence.py`.
Its receipt must bind the implementation actually verified. After a relevant
change, rerun affected verification, retain the new raw output and command
receipt, and update the hashes with that evidence. Refreshing hashes alone
does not establish acceptance. Historical receipts remain dated rather than
being rewritten as current results.

Agent discovery uses a 2048-byte handoff budget. Intentional growth requires
reviewing that budget while preserving safety boundaries and authoritative
links. This is an output-byte budget, not a tokenizer measurement.
