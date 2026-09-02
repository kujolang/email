# Performance and load plan

No throughput claim is made. Required future benchmark profiles are tiny VPS, medium business node, high-throughput multi-domain node and PostgreSQL multi-node.

Measure SMTP connections/sec, messages/sec, enqueue/dequeue latency, memory per connection and metadata row, streaming body memory, API/webhook throughput, DKIM signing throughput, DNS cache behavior, storage growth, trace overhead and crash recovery. Record hardware/runtime/config, percentiles, saturation, errors and RunLedger/Eval evidence.

Current evidence proves the HTTP attachment route accepts more than 8 MiB through a fixed 64 KiB runtime buffer, enforces a 20 MiB Email ceiling and leaves recoverable private residue after a forced process stop. This is bounded-memory contract evidence, not a throughput, concurrency or production-load benchmark.
