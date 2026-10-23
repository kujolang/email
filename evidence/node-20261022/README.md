# Node 26.12.1 compatibility — 2026-10-22

The repository default is Node 26.12.1. The TypeScript SDK remains dependency-free;
its existing engines constraint also admits patched Node 22.23.4 and 24.22.1 branches.
No SDK version or release is changed.

## Verified checks

- `tests/sdk_clients_test.sh`: Python, TypeScript and Kujo client contracts passed,
  including the bounded one-byte-fragment response case under a 96 MiB Node heap.
- `tests/sdk_packaging.sh`: 25 checks passed, including reproducible archives and
  fresh Python and npm consumer installation.
- The full `make verify` static, unit and integration phases passed.
- PackWrite validation and strict `specs/email-v1.spec.json` validation passed.

The host used Node 26.12.1 and the retained source-pinned Kujo 1.5.0 runtime:
source `3efa60cf2e7dc89607a9988509b16cc125375140`, executable SHA-256
`1dbdf860b2c8ff1122e356e237ef717ec0f130b80471cec4a29c15dd661d5cce`.
Raw verification logs are retained in the operator report directory
`~/.codex/reports/private-three-updates-20261022/`.

These checks do not renew external production certification. Existing gates in
`docs/PRODUCTION_READINESS.md` remain applicable.

## Evaluation follow-up

The initial product Eval was 140/142 passing, with no skipped cases. It exposed
an SMTP fixture readiness race (an observer could read a newly created, empty
port file) and exhausted the existing 900-second native fuzz case deadline
while compiling dependencies. The failed report is retained as
`email-eval-initial.json` in the operator report directory.

Both SMTP fixtures now stage the complete port value before atomic publication.
A deterministic observer test rejects the former publication behavior; all seven
startup cases and 28 concurrent SMTP checks pass through a bounded Loop run.
Production SMTP behavior and test deadlines are unchanged. Native fuzz build
setup was completed separately as documented in `docs/VERIFICATION.md`; both
gzip and ZIP targets then passed. The generated fuzz lock and executable hashes
are retained with the report.

The original two failed Eval cases were rerun with `--only-failed`: 2 passed,
0 failed, 140 filtered out, in 53,031 ms. All 142 unique cases are therefore
verified across the initial run and targeted rerun; this is not a claim of
one uninterrupted 142/142 passing run. See [receipt](verification.json).
