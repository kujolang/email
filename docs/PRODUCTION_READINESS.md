# Production readiness assessment

Verdict: **NOT READY FOR PRODUCTION OR INTERNET EXPOSURE**.

Last assessed: **2026-09-12**, continuation implementation pushed as Email
`17fd148`, `e51b486`, `5e57c63` and `5bd0179`; local verification passes. Canonical read-only diagnostics
remain `kujo doctor email`. Historical results below retain their dated scope.

## Current verification status

The historical [repository audit](audits/repository-hardening.md) records 15 fixes.
Its remaining quarantine-release gap is now implemented and verified, including
five additional fixes recorded in the [continuation audit](audits/quarantine-release-continuation.md).
The [current acceptance receipt](../evidence/quarantine-release/README.md) binds
the verified implementation. No external gate was completed.

| Evidence | Latest result | Limit |
| --- | --- | --- |
| Product Eval | 142/142, zero failed/skipped | Pinned Linux runtime, local fixtures |
| Focused hardening Eval | 3/3, zero failed/skipped | Policy/input/SDK, indexed migration and real HTTPS regressions |
| Repository verification | Uninterrupted make verify passes | Prior failing baseline and host/VM interruptions retained |
| Strict Spec / PackWrite / Loop | Product/release Specs and PackWrite pass; final [Loop verdict](../.loop-engineering/SUMMARY.md) | 18 configured gates; external work still determines partial readiness |
| Workcell | Updated release implementation, 19 Kujo invocations, four configuration checks, integrity verified, cleanup complete | Network none; existing image emits static warnings; runtime assertions pass |
| Protocol/parser soak | 20,500 matching assertions, five repeats per engine | Bounded deterministic corpus |
| Native fuzz | Current five-target smoke: 321,708 executions, no crash, timeout or OOM; Email native decompression Eval passes | 20 seconds configured per target; historical 120-second gzip/ZIP campaign retained separately |
| Security/correctness | Manual boundary review and regression tests | Deep-security-scan skipped; no exhaustive security claim |

Earlier runtime callback, independent DKIM and provider work remains documented
in [runtime follow-up evidence](../evidence/runtime-followup/README.md). The
completed audit did not rebuild or change sibling runtime source. The current
continuation includes separate Workcell and runtime follow-ups, recorded in the
[continuation receipt](audits/quarantine-release-continuation.md).

## Work remaining before a complete pre-certification claim

1. **Commission a controlled real-mail pilot.** Select the domain/test subdomain,
   host, storage and delivery route. Configure public DNS/PTR and TLS, verify
   authentication and external open-relay protection, then test with mailboxes
   the operator controls. Live inbound/outbound delivery, bounce/suppression,
   unsubscribe and webhook behavior need evidence from that deployment. Follow
   the [certification handoff](../agent/PRODUCTION_CERTIFICATION_HANDOFF.md);
   local acceptance grants no authority to provision or expose public services.
   S3 and production PostgreSQL certification apply when those services are
   selected. The completed [quarantine-release contract](QUARANTINE_RELEASE.md)
   is available to operators; its upgrade and restore constraints remain binding.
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
