# Performance and load evidence

No production capacity claim is made. The first measured profile is an optimized Kujo runtime on one local loopback node. Required future profiles remain a tiny Linux VPS, medium business node, high-throughput multi-domain node and PostgreSQL multi-node deployment.

Measure SMTP connections/sec, messages/sec, enqueue/dequeue latency, memory per connection and metadata row, streaming body memory, API/webhook throughput, DKIM signing throughput, DNS cache behavior, storage growth, trace overhead and crash recovery. Record hardware/runtime/config, percentiles, saturation, errors and RunLedger/Eval evidence.

Current evidence proves the HTTP attachment route accepts more than 8 MiB through a fixed 64 KiB runtime buffer, enforces a 20 MiB Email ceiling and leaves recoverable private residue after a forced process stop. A separate native-TLS fixture runs six simultaneous health, authorization, submission, raw-upload and hostile-framing clients through four bounded workers; admission tests prove per-IP active/rate ceilings and a killed-session lease expires before reuse. This is bounded concurrency/recovery contract evidence, not a throughput or production-load benchmark.

## Bounded single-node benchmark contract

`tests/performance_load.sh` runs without Internet access and records one schema-validated `dev.kujolang.email.performance-report.v1` document. It measures concurrent native HTTPS transactional acceptance, concurrent inbound SMTP with STARTTLS and the complete bounded parse/authentication path, durable queue lease/result transitions, RSA-2048 DKIM signing, deterministic DNS normalization/plan construction, policy/retry decisions, peak service RSS, database bytes, retained raw-content bytes and event/row counts. `tests/load_client.py` limits runs to 1,000 connections and 128 workers; the harness further limits release evidence to 256 connections and 32 workers. Services are explicitly drained after measurement and any request error fails the run.

The API measurement includes a bcrypt credential verification, sender authorization, abuse reservations, policy, persistence and response for every new TLS connection. Queue latency intentionally includes two fresh Kujo CLI processes as well as the durable lease, attempt, reputation, event and state transitions. The SMTP measurement includes a fresh STARTTLS connection and full inbound processing for every message. These boundaries make the reported figures conservative end-to-end development measurements, not isolated socket microbenchmarks.

The canonical output is kept under Muzzle and cited below after each evidence run. The eight-message/two-worker profile is both the current local evidence run and the executable Eval gate. Results must always be interpreted with their captured operating-system, CPU-count, concurrency and error fields. No arbitrary marketing threshold is a release gate; zero errors, correct persisted cardinalities, positive timings and schema validity are gates. Higher sustained-load profiles remain incomplete.

## 2026-09-05 measured result

The optimized-runtime Muzzle run
`performance-load-1788571671068-0baeb0f4ef5143c7a232566cacec2cd9`
passed in 151.909 seconds on Darwin 25.3.0, x86-64, 12 logical CPUs. The
complete report is in its 2.8 KiB Muzzle log; the summary below is deliberately
small.

| Surface | Configuration | Result | p95 latency | Peak server RSS |
|---|---:|---:|---:|---:|
| Native HTTPS submission | 8 new TLS connections, concurrency 2 | 0.192 accepted messages/s, 0 errors | 10,880.031 ms | 165,392 KiB |
| Inbound STARTTLS SMTP | 8 new TLS connections, concurrency 2 | 0.815 messages/s, 0 errors | 874.081 ms | 115,576 KiB |
| Durable queue transition | 8 sequential lease/result pairs, two fresh CLI processes each | 0.133 pairs/s, 0 errors | 10,490.163 ms | included in process boundary |
| RSA-2048 DKIM | 32 signatures | 11.845 signatures/s | n/a | in-process |
| Deterministic DNS plan | 200 plans | 28.065 plans/s | n/a | in-process |
| Policy plus retry | 1,000 pairs | 210.648 pairs/s | n/a | in-process |

The resulting SQLite database was 770,048 bytes for eight outbound messages,
eight inbound messages, eight attempts and 89 immutable events. No raw content
remained after the fixture lifecycle. A separate Eval run passed the same gate
in 86.604 seconds and is preserved in `eval_results/performance-load/`.

These numbers are far below a production ESP target. An exploratory
32-message/eight-worker run exceeded the service's 120-second scheduler bound,
and repeated high-process-pressure runs encountered operating-system fork
exhaustion in the development host before the bounded eight-message profile
passed with a reduced shell stack. This is evidence of a performance/resource
amplification limitation, not an acceptable capacity result. Authentication
cost, per-request worker startup, VM/process startup and database serialization
must be profiled and optimized before any medium/high-volume claim.
