# Production readiness assessment

Verdict: **NOT READY FOR PRODUCTION OR INTERNET EXPOSURE**.

Last assessed: **2026-10-13**. The latest credential/SDK, SMTP fixture and webhook
lease hardening is at `701d95e`. Uninterrupted full verification passes 142/142
Eval with zero failures/skips; isolated Workcell passes 31 top-level invocations,
14 controlled children and four configuration checks, with network disabled and
integrity/cleanup verified. All seven configured strict Specs, PackWrite and
Fence pass. The unchanged-source baseline and first final campaign failed in
SMTP fixture startup; explicit bounded setup readiness corrects that defect
without relaxing network or Eval deadlines. Stale webhook completion now
preserves replacement leases. Failed and interrupted attempts remain retained.
See the
[current audit](audits/repository-hardening-2026-10-12.md).
Canonical read-only diagnostics remain `kujo doctor email`. The September 26
passing results below are historical acceptance at checkpoint `72286f5`.

**Historical September 26 source-pinned runtime campaign:** verification passed 142/142 Eval on
Kujo `3efa60c`; source-matched Linux Workcell also passes. The first run's
141/142 result remains preserved. A separately reproduced tenant-directory
permission race is fixed with deterministic regression coverage. See the
[continuation evidence](../evidence/source-pinned-certification/README.md).
The earlier passing results below remain valid only for their recorded inputs
and runtime. The [October receipt](../evidence/hardening-20261012/README.md)
binds the current tested inputs to the same retained source-pinned runtimes.

## September 26 acceptance (historical)

The historical [repository audit](audits/repository-hardening.md) records 15 fixes.
Its remaining quarantine-release gap is now implemented and verified, including
five additional fixes recorded in the [continuation audit](audits/quarantine-release-continuation.md).
The [September 25–26 audit](audits/repository-hardening-2026-09-25.md) adds nine
validated corrections covering SDK boundaries, response allocation, scheduler
budgets/restarts, fixture setup and evidence integrity. All nine fixes pass
uninterrupted verification and 142/142 Eval. The
[historical acceptance receipt](../evidence/quarantine-release/acceptance-20260926-source-pinned.json) binds the tested
inputs and runtime provenance. No external gate was completed.

| Evidence | Latest result | Limit |
| --- | --- | --- |
| Product Eval | Final checkpoint 142/142, zero failed/skipped | macOS runtime built from Kujo `3efa60c`, local fixtures |
| Historical focused hardening Eval | 3/3, zero failed/skipped | Policy/input/SDK, indexed migration and real HTTPS regressions |
| Repository verification | Final static, unit and integration suites pass | Source-pinned baseline 141/142 and older failed campaigns are retained |
| Strict Spec / PackWrite / Loop | Four strict Specs and PackWrite pass; all 20 Loop gates pass | Overall Loop verdict is partial solely for the ten external checklist items |
| Workcell | Final checkpoint: 27 top-level Kujo invocations, 14 controlled child starts, four configuration checks, integrity verified, cleanup complete | Network none; Linux binary built from the same Kujo source; static warnings retained |
| Historical protocol/parser soak | 20,500 matching assertions, five repeats per engine | Dated bounded deterministic corpus; fresh cross-runtime protocol fuzz and repeatability Eval also pass |
| Native fuzz | Pinned-source preparation: 3,669 gzip/ZIP executions, no crash, timeout or OOM; final native Eval also passes | Ten seconds configured per target; cold build prepared separately; actual nightly compiler recorded, mutable upstream selector remains a follow-up |
| Security/correctness | Manual boundary review and regression tests | Deep-security-scan skipped; no exhaustive security claim |

Earlier runtime callback, independent DKIM and provider work remains documented
in [runtime follow-up evidence](../evidence/runtime-followup/README.md). The
current continuation changes only Email and builds immutable Kujo `3efa60c`
archives, without editing sibling source. Host and Linux build settings differ
and are recorded separately. The older source-unknown binaries and `761c75a`
fuzz campaign remain historical evidence. These local receipts certify only
their bounded fixtures and exact inputs, not a future build or deployment.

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
   and independent DKIM/SMTP oracles are recorded. The [September 26 refresh](PROVIDER_REQUIREMENTS_2026-09-26.md)
   rechecks Google/Microsoft guidance; direct Yahoo refresh remains rate-limited.
   Deep-security-scan remains skipped at the user's direction.
3. **Continue profiling and optimization before capacity claims.** The measured
   HTTPS throughput and latency do not demonstrate medium/high-volume capacity.
   Preserve durability, tenant isolation and ambiguous-send protection while
   investigating startup, authentication and database contention. The native
   byte-count primitive removes one measured hot path; it does not prove a
   production throughput or latency target.

The actionable checklist is [agent/TODO.md](../agent/TODO.md). A clean working
tree and passing configured gates do not close these items.

## Performance and agent-output limits

The September 25 SDK comparison removes **6,291,524 bytes of redundant encoding
per sampled response**, preserving the decoded result hash and all response
bounds. Three paired medians are **69.043 → 35.920**, **41.205 → 36.661** and
**54.884 → 38.372 ms**. This is synthetic large-response decoding work under
local contention, not SMTP/HTTPS mail throughput, peak memory or token savings.
[Exact measurements](../evidence/sdk-boundary-hardening/performance.json).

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
