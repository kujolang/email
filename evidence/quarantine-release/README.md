# Quarantine-release acceptance evidence

Local acceptance passes at Email program checkpoint `701d95e`: uninterrupted
`make verify`, 142/142 Eval with zero failures/skips, PackWrite and all seven
configured strict Specs (six bound product/behavior Specs plus the repository
audit Spec). Fresh Workcell passes 31 top-level invocations, 14 controlled
child starts and four configuration checks with network disabled and verified
integrity/cleanup. Host and Linux runtimes both bind Kujo source `3efa60c`, with
separate compiler/build/binary receipts. The previous source-unknown acceptance
is preserved in `acceptance-20260926-retained-runtime.json`; September 26
source-pinned acceptance is preserved in `acceptance-20260926-source-pinned.json`.
`acceptance.json` binds the verified inputs and component evidence; the final
configured gate verdict is in [Loop Engineering](../../.loop-engineering/SUMMARY.md).
The [October hardening continuation](../hardening-20261012/README.md) records
six fixes, current verification and retained failed/interrupted attempts.
The [source-pinned continuation](../source-pinned-certification/README.md)
retains the earlier CAS fix, failed attempts, measurements and runtime provenance.
The [September 25–26 audit](../../docs/audits/repository-hardening-2026-09-25.md)
retains the preceding nine fixes and their historical acceptance.
The [production assessment](../../docs/PRODUCTION_READINESS.md) remains authoritative
for the incomplete external gates.

## Historical September 12 component receipts

The unchanged `acceptance-20260912.json` preserves acceptance of `5bd0179`.
The following files and the [continuation audit](../../docs/audits/quarantine-release-continuation.md)
retain their September 12 scope; they are not fresh verification of `bc188e2`.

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
