# Performance and load evidence

The latest [runtime follow-up measurements](../evidence/runtime-followup/performance-pair.json)
record improved throughput and latency in one paired eight-message local run.
The [byte-count comparison](../evidence/runtime-followup/byte-length-pairs.json)
also isolates the native counting improvement. See [current readiness](PRODUCTION_READINESS.md)
for the measured values and limits; neither result establishes sustained
production capacity or replaces the 64-message baseline below.

The [2026-09-06 paired development measurements](../evidence/precert-hardening/README.md)
retain eight-message before/after runs, the stalled-body admission regression
and compact CLI byte counts. HTTPS p95 worsened in the small paired sample;
no throughput improvement was claimed for that earlier sample. The demonstrated fix removes body
intake from the mutation lease. Historical sustained receipts below are intact.

No production capacity claim is made. The first measured profile is an optimized Kujo runtime on one local loopback node. Required future profiles remain a tiny Linux VPS, medium business node, high-throughput multi-domain node and PostgreSQL multi-node deployment.

Measure SMTP connections/sec, messages/sec, enqueue/dequeue latency, memory per connection and metadata row, streaming body memory, API/webhook throughput, DKIM signing throughput, DNS cache behavior, storage growth, trace overhead and crash recovery. Record hardware/runtime/config, percentiles, saturation, errors and RunLedger/Eval evidence.

Current evidence proves the HTTP attachment route accepts more than 8 MiB through a fixed 64 KiB runtime buffer, enforces a 20 MiB Email ceiling and leaves recoverable private residue after a forced process stop. A separate native-TLS fixture runs six simultaneous health, authorization, submission, raw-upload and hostile-framing clients through four bounded workers; admission tests prove per-IP active/rate ceilings and a killed-session lease expires before reuse. This is bounded concurrency/recovery contract evidence, not a throughput or production-load benchmark.

## Bounded single-node benchmark contract

`tests/performance_load.sh` runs without Internet access and records one schema-validated `dev.kujolang.email.performance-report.v1` document. It measures concurrent native HTTPS transactional acceptance, concurrent inbound SMTP with STARTTLS and the complete bounded parse/authentication path, durable queue lease/result transitions, RSA-2048 DKIM signing, deterministic DNS normalization/plan construction, policy/retry decisions, peak service RSS, database bytes, retained raw-content bytes and event/row counts. `tests/load_client.py` limits runs to 1,000 connections and 128 workers; the harness further limits release evidence to 256 connections and 32 workers. Services are explicitly drained after measurement and any request error fails the run.

The API measurement includes a bcrypt credential verification, sender authorization, abuse reservations, policy, persistence and response for every new TLS connection. Queue latency intentionally includes two fresh Kujo CLI processes as well as the durable lease, attempt, reputation, event and state transitions. The SMTP measurement includes a fresh STARTTLS connection and full inbound processing for every message. These boundaries make the reported figures conservative end-to-end development measurements, not isolated socket microbenchmarks.

The canonical output is retained in `evidence/sustained-hardening/` and the raw
process output remains under Muzzle. The current bounded profile uses 64
messages per network surface with four clients, plus a 32-message two-node
PostgreSQL scheduler race. Results must always be interpreted with their
captured operating-system, CPU-count, concurrency and error fields. No
arbitrary marketing threshold is a release gate; zero errors, correct
persisted cardinalities, positive timings and schema validity are gates. A
medium-business or high-volume capacity profile remains incomplete.

## 2026-09-05 sustained result

Muzzle run `performance-load-1788653867162-6d448776490a4a40932a303f9d3d0371`
passed in 656.683 seconds on Darwin 25.3.0, x86-64, 12 logical CPUs. The exact
schema-valid report is `evidence/sustained-hardening/single-node.json`.

| Surface | Configuration | Result | p95 latency | Peak server RSS |
|---|---:|---:|---:|---:|
| Native HTTPS submission | 64 new TLS connections, concurrency 4 | 0.130 accepted messages/s, 0 errors | 68,616.592 ms | 221,064 KiB |
| Inbound STARTTLS SMTP | 64 new TLS connections, concurrency 4 | 1.939 messages/s, 0 errors | 1,284.330 ms | 143,260 KiB |
| Durable queue transition | 8 sequential lease/result pairs, two fresh CLI processes each | 0.120 pairs/s, 0 errors | 8,911.203 ms | included in process boundary |
| RSA-2048 DKIM | 32 signatures | 9.108 signatures/s | n/a | in-process |
| Deterministic DNS plan | 200 plans | 20.218 plans/s | n/a | in-process |
| Policy plus retry | 1,000 pairs | 147.182 pairs/s | n/a | in-process |

The resulting SQLite database was 1,433,600 bytes for 64 outbound messages, 64
inbound messages, eight attempts and 593 immutable events. No raw content
remained after the fixture lifecycle. The combined hardening Eval passes 12/12
in `eval_results/sustained-hardening/`.

The two-node PostgreSQL campaign delivered 32 messages exactly once through
two scheduler nodes and an authenticated STARTTLS relay fixture in 160 seconds,
with 32 allowed Guard decisions and zero duplicate attempts. Muzzle run
`postgres-cluster-sustained-1788650279687-a5b28af23648411680a079a1fdfe8b9d`
retains its raw output; the content-free receipt is
`evidence/sustained-hardening/postgres-cluster.json`.

These numbers remain far below a production ESP target. HTTPS mutations are
currently serialized through the single-node SQLite safety lease, producing
68.6-second p95 latency under four-client host pressure. Authentication cost,
per-request worker startup, VM/process startup and database serialization must
be profiled and optimized before any medium/high-volume claim. The successful
campaign proves boundedness, durability and long-lived scheduler behavior; it
does not clear production capacity.
