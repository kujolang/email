# Production readiness assessment

Verdict: **NOT READY FOR PRODUCTION OR INTERNET EXPOSURE**.

Last assessed: **2026-09-07**, Email implementation through
`c8aad0b744d7b40816e5b0aa1774e54de0c76b1d`. Canonical read-only diagnostics
remain `kujo doctor email`. Historical results below retain their dated scope.

## Current verification status

The [repository audit](audits/repository-hardening.md) records 15 fixes and one
open repository-local contract gap. The [current evidence index](../evidence/repository-hardening/README.md)
supersedes previous current-status summaries. No external gate was completed.

| Evidence | Latest result | Limit |
| --- | --- | --- |
| Product Eval | 140/140, zero failed/skipped | Pinned Linux runtime, local fixtures |
| Focused hardening Eval | 3/3, zero failed/skipped | Policy/input/SDK, indexed migration and real HTTPS regressions |
| Repository verification | Staged prefix and continuations pass, followed by complete product Eval | Not one uninterrupted make verify; failed attempts retained |
| Strict Spec / PackWrite / Loop | 16/16 passed; [gate receipt](../.loop-engineering/SUMMARY.md) | 16 configured gates; open work still determines partial readiness |
| Workcell | Final implementation, 17 Kujo invocations, four configuration checks, integrity verified, cleanup complete | Network none; unchanged sandbox limits |
| Protocol/parser soak | 20,500 matching assertions, five repeats per engine | Bounded deterministic corpus |
| Native fuzz | gzip/ZIP, 120 seconds configured each; no crash, timeout or OOM artifacts | Source/toolchain/lock provenance retained; bounded campaign |
| Security/correctness | Manual boundary review and regression tests | Deep-security-scan skipped; no exhaustive security claim |

Earlier runtime callback, independent DKIM and provider work remains documented
in [runtime follow-up evidence](../evidence/runtime-followup/README.md). The
current audit does not rebuild or change sibling runtime source.

## Work remaining before a complete pre-certification claim

1. **Define a supported quarantine-release workflow.** Automatic evaluation
   must keep quarantine binding. No supported authorized release command exists.
   Operator authority, scope, fresh-state approval, immutable audit and safe
   post-release limits need an explicit contract. This is repository-local work,
   not an account requirement. Do not bypass it with database edits.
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

The 2026-09-07 paired 100,000-row SQLite fixture measures due-queue query
median **56.785 → 0.021 ms** and tenant-event paging **57.562 → 1.185 ms**,
with identical result hashes and migration rollback/concurrency checks.
Malformed SDK exception projection falls **32,768 → 24 bytes**, retaining the
full response separately. These are SQL and output-byte measurements, not
production throughput or tokenizer counts. [Retained measurements](../evidence/repository-hardening/README.md).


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
