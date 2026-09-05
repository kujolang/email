# Protocol fuzzing

`tests/protocol_fuzz_test.kujo` is the deterministic Kujo-level fuzz campaign.
It derives 128 bounded hostile strings from a versioned seed and exercises SMTP
commands and replies, MIME messages and parameters, structured headers and
addresses, DKIM canonicalization, DSN, ARF, DMARC failure reports, DMARC
aggregate reports and TLS-RPT. Each corpus run performs 2,048 parser assertions;
two in-process repetitions add determinism and digest assertions.

Run both runtimes:

```bash
../kujo/target/debug/kujo run tests/protocol_fuzz_test.kujo
../kujo/target/debug/kujo run --interpreter tests/protocol_fuzz_test.kujo
```

Both must report the same corpus digest. Muzzle workflow `protocol-fuzz` retains
the raw output while keeping it out of active agent context. Any future crash or
contract violation must be reduced to the smallest fixture and committed before
the generator changes.

Kujo core also exposes `gzip_bounded` and `zip_single_bounded` cargo-fuzz
targets for the exact bounded decompression primitives used by inbound
attachment and DMARC-report handling. They accept arbitrary bytes, cap each
input at 64 KiB, cap expanded output at 256 KiB, and include reviewed textual
hex seeds that enter successful gzip and ZIP decoding paths. Run the bounded
Email gate with:

```bash
FUZZ_SECONDS=15 bash tests/native_binary_fuzz.sh
```

The harness selects a keg-only Homebrew LLVM on macOS when the platform
`clang++` lacks libc++ headers, but preserves an explicit `CXX` override. The
September 4, 2026 reviewed-seed Muzzle run completed 4,124 gzip executions and
4,297 ZIP executions in 16 seconds per target, reaching 885/713 edges and
1,037/879 features respectively. Peak RSS was 413/412 MiB; the slowest unit was
below one second and no crash, timeout or OOM artifact was produced. The full
compiler and libFuzzer output is retained in Muzzle report
`native-binary-fuzz-1788566864018-be85e34188ec4ca6a08e81e8982eaf35`.
Kujo commits `fb5c0e8` and `2a02a3d` contain the targets and isolated-run
contract. This closes the native binary-input target gap for the two reusable
decompression primitives; long-duration continuous soak and the remaining
process-level protocol campaigns are still release work.
