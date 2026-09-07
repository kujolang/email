# Production readiness assessment

Verdict: **NOT READY FOR PRODUCTION OR INTERNET EXPOSURE**.

Last assessed: **2026-09-06**, including Email behavior through `01974a5`
and Kujo `c3522a8` / `114a5a9`. This is the current readiness summary. The dated implementation
history below records earlier bounded evidence; it does not override the open
items here. Canonical read-only diagnostics remain `kujo doctor email`.

## Current verification status

The follow-up fixes the imported VM callback defect and additional DNS, SMTP,
Unicode storage and DKIM correctness issues. Isolated Workcell verification now
passes. Final repository verification is being refreshed; production remains
blocked. See the [follow-up ledger](../evidence/runtime-followup/README.md).

| Evidence | Latest result | Limit |
| --- | --- | --- |
| Runtime callback/native-byte contracts | 8/8 passed on Linux and macOS, both engines per test | Source containing `c3522a8` required; published 1.3.1 predates the fix |
| Runtime regressions | 842 library passes, 7 ignored; 86 native boundary passes; 123 other security/parity/inventory passes | Bounded suite selection; rebased Linux library run also passes |
| Product Eval | Latest campaign at `197ca29`: 134 passed, 3 failed, 0 skipped | HTTPS intermittent assertion, fuzz compilation timeout and inbound fixture startup; final pass still required |
| Focused hardening Eval | 2/2 passed | Covers the selected regressions |
| Runtime follow-up Eval | 3/3 passed at `88ed3f2` | Includes 16 independent DKIM cases, DNS replay negatives and compact output parity |
| S3-specific Eval | 7/7 passed | Unicode/SigV4, local PostgreSQL lifecycle and recovery; no external vendor certification |
| Configured Loop gates | 14/14 passed at `8d7bfb4` | Includes strict product/slice Spec and PackWrite; overall Loop status remains partial |
| Repository tests | Uninterrupted `make check` and `make test` pass at `197ca29` | The following product Eval fails; this is not a complete `make verify` pass |
| Protocol/parser soak | Fresh 20,500 matching assertions passed, five runs per engine | Bounded deterministic corpus; [receipt](../evidence/runtime-followup/protocol-fuzz.json) |
| Native decompression fuzz | gzip and single-file ZIP passed 120 seconds each | No crash, timeout or OOM artifacts; [receipt](../evidence/runtime-followup/native-fuzz.json) |
| Isolated Workcell workload | Pass at Email `01974a5`, corrected Linux runtime; integrity pass and cleanup complete | Run `wc-e28295137c614f6c9fee1f1fc8495cd0`; network none, isolated clone, untrusted fixtures |
| Security/correctness review | Manual boundary review and reproduced fixes recorded | [Scope and limits](../evidence/runtime-followup/review.md); deep-security-scan skipped; no exhaustive absence claim |

Results, raw-run references and scope limits are in the
[hardening ledger](../evidence/precert-hardening/README.md),
[machine receipt](../evidence/precert-hardening/receipt.json) and
[product Eval summary](../evidence/precert-hardening/product-eval-summary.json).
The newer [follow-up evidence](../evidence/runtime-followup/README.md)
supersedes historical callback and stopped-VM blockers. No public certification
gate was completed in either slice.

## Work remaining before a complete pre-certification claim

1. **Finish final verification.** Retain a fresh uninterrupted `make verify`,
   follow-up Eval, Spec, PackWrite, Loop and fuzz receipt after the latest fixes.
   The earlier split run and the process-pressure failure are not clean passes.
2. **Recheck provider requirements at certification.** Manual protocol review
   and independent DKIM/SMTP oracles are recorded. The [provider follow-up](PROVIDER_REQUIREMENTS_2026-09-06.md)
   checks Google/Microsoft and cached Yahoo guidance; direct Yahoo refresh was
   rate-limited. Deep-security-scan remains skipped at the user's direction.
3. **Continue profiling and optimization before capacity claims.** The measured
   HTTPS throughput and latency do not demonstrate medium/high-volume capacity.
   Preserve durability, tenant isolation and ambiguous-send protection while
   investigating startup, authentication and database contention. The native
   byte-count primitive removes one measured hot path; it does not prove a
   production throughput or latency target.

The actionable checklist is [agent/TODO.md](../agent/TODO.md). A clean working
tree and passing configured gates do not close these items.

## Performance and agent-output limits

The retained 2026-09-05 sustained profile used 64 messages at concurrency four:
HTTPS achieved **0.130 accepted messages/s with 68.6-second p95**. It remains the
sustained local baseline, not a production-capacity result.

The latest 2026-09-06 paired eight-message/concurrency-four measurements use
the same macOS host and harness for both sides, with Linux verification active.
Before is Email `89524b0` with the retained runtime; after is Email `9526462`
with the corrected runtime. Both complete with zero request errors:

| Metric | Before | After |
| --- | ---: | ---: |
| HTTPS accepted messages/s | 0.416 | 0.473 |
| HTTPS p95 milliseconds | 16,716.294 | 12,397.479 |
| SMTP messages/s | 1.319 | 1.610 |
| Queue transition pairs/s | 0.309 | 0.356 |

These measurements improve on their paired baseline, but one small contended
comparison does not establish sustained capacity or supersede the 64-message
baseline. [Exact measurements and provenance](../evidence/runtime-followup/performance-pair.json)
also distinguish execution timestamps from the harness's fixed fixture clock.
The separate stalled-body regression demonstrates that a slow request body no
longer holds the mutation lease.

The follow-up's paired byte-count benchmark uses identical input and runtime:
64 calls over 917,504 UTF-8 bytes fall from a median **1,633.118 ms to
143.408 ms** (about **11.4×**, 91.2% reduction). Background compilation was
active. [Three paired measurements](../evidence/runtime-followup/byte-length-pairs.json)
establish a narrow counting improvement, not end-to-end capacity.

Opt-in `--compact` preserves exact JSON and repeatability. Current sampled queue
output is 301 → 245 bytes; DNS is 2,987 → 2,081 bytes. DNS includes new approval
target metadata, adding 49 compact bytes over the earlier plan. Regression
ceilings are 512 and 4,096 compact bytes for these fixtures. These are **byte
measurements**, not tokenizer counts or a global agent-output bound.

## External certification: all ten gates remain open

| Gate | Required evidence |
| --- | --- |
| 1. Selected S3-compatible service | Real vendor/bucket certification, including operational storage policy |
| 2. Production PostgreSQL | Selected-service backup/restore and disaster-recovery drill |
| 3. Public Linux host and TLS | Stable public IP, production certificates and deployed service evidence |
| 4. DNS and PTR/rDNS | Authorized public record application, propagation and provider-controlled reverse DNS |
| 5. External open-relay probe | Fresh independently signed receipt bound to the real public listener |
| 6. Mail authentication and transport | Live SPF, DKIM, DMARC, MTA-STS and TLS-RPT proof |
| 7. Outbound delivery | Controlled direct-to-MX delivery and configured relay fallback |
| 8. Public inbound flows | SMTP, one-click unsubscribe and signed webhook evidence |
| 9. Provider feedback | Real Google, Yahoo and Microsoft enrollment and ingestion |
| 10. Production capacity and soak | Defined medium/high-volume thresholds and production-host soak/failure evidence |

Use the [production-certification handoff](../agent/PRODUCTION_CERTIFICATION_HANDOFF.md)
for operator inputs, execution order, safety stops and acceptance criteria.
Local implementation, loopback interoperability, historical systemd evidence
and fixture escape hatches cannot substitute for these receipts. No public
deployment, DNS mutation, Internet send or production credential use is
authorized merely by this readiness assessment.

## Historical evidence

Detailed implementation history is maintained in [Implementation report](IMPLEMENTATION_REPORT.md)
and the [evidence index](../evidence/INDEX.md). Dated receipts establish only
their stated local scope. Earlier readiness narratives remain in Git history;
they do not override the current status above.
