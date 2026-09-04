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

This campaign covers deterministic Kujo string/parser boundaries. Native
binary-input fuzzing for reusable Rust runtime primitives and sustained
coverage-guided soak remain explicit release work; this artifact does not claim
their completion.
