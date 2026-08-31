# Architecture

Kujo Email separates a versioned control plane from a bounded data plane. Both consume the same canonical models and emit immutable events.

```text
Control: tenants/domains/credentials/DNS/policy/routes/pools/suppression/reputation
                                  |
                         canonical contracts
                                  |
Data: submit -> validate -> policy -> suppression -> durable queue -> guard -> transport
```

The implemented foundation is Kujo source. `src/core.kujo` contains deterministic policy, SMTP state, retry, DNS planning/verification, TLS readiness, provider grouping, Reputation Guard transitions and Doctor readiness. `src/smtp.kujo` contains the bounded SMTP reply parser/classifier, CRLF/header-injection controls, byte-accurate size accounting, dot stuffing, deterministic message serialization and STARTTLS delivery plans. `src/main.kujo` supplies a SQLite/WAL-backed local control/queue CLI, idempotent acceptance, pre-queue suppression, immutable events and body-free trace output.

External network delivery is disabled. TLS sockets and record-aware DNS are now reusable Kujo core primitives, but the Email SMTP network worker/listener, DKIM canonical signing, bounded inbound MIME, HTTP server, outbound scheduler and provider adapters remain explicit incomplete slices. Their adapter boundaries are stable, but enterprise/production readiness is not claimed.

SQLite/WAL is the single-node backend. The schema separates messages, queue state, events, suppressions and domains. PostgreSQL/object storage are deferred behind the same conceptual storage boundary; multi-node safety is not yet tested.
