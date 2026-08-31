# Architecture

Kujo Email separates a versioned control plane from a bounded data plane. Both consume the same canonical models and emit immutable events.

```text
Control: tenants/domains/credentials/DNS/policy/routes/pools/suppression/reputation
                                  |
                         canonical contracts
                                  |
Data: submit -> validate -> policy -> suppression -> durable queue -> guard -> transport
```

The implemented foundation is Kujo source. `src/core.kujo` contains deterministic policy, SMTP state, retry, queue-result and lease-recovery decisions, DNS planning/verification, TLS readiness, provider grouping, Reputation Guard transitions and Doctor readiness. `src/smtp.kujo` contains the bounded SMTP reply parser/classifier, CRLF/header-injection controls, byte-accurate size accounting, dot stuffing, deterministic message serialization and STARTTLS delivery plans/client. `src/dkim.kujo` implements bounded relaxed canonicalization, RSA-SHA256 signing and artifact verification without emitting private key material. `src/main.kujo` supplies a SQLite/WAL-backed local control/queue CLI and loopback HTTP control plane, tenant-bound scoped credentials, idempotent acceptance, authenticated sender enforcement, pre-queue suppression, atomic lease claims, immutable attempt records, expired-lease recovery, immutable events and body-free tenant-scoped trace output.

Internet delivery is disabled. The Kujo SMTP client performs a bounded command/reply exchange, requires an exact STARTTLS capability, verifies the certificate and hostname through Kujo TLS, reissues EHLO after upgrade, signs with the one active verified DKIM selector, serializes and dot-stuffs the bounded message, and returns normalized remote evidence. Its only CLI entry is hard-gated to loopback fixture delivery; an independent Python standard-library fixture proves interoperability, signed-wire insertion and downgrade refusal. DKIM relaxed canonicalization/RSA-SHA256 cryptography and the local rotation lifecycle are independently verified. The HTTP server shares the canonical submission/suppression/trace models, rejects oversized bodies in Kujo core before route dispatch, and binds only to loopback. Public HTTPS termination, concurrent serving, multi-recipient/HTML/attachment submission, the production SMTP worker/listener, inbound DKIM verifier, bounded inbound MIME, outbound scheduler and provider adapters remain explicit incomplete slices. Their adapter boundaries are stable, but enterprise/production readiness is not claimed.

SQLite/WAL is the single-node backend. The schema separates messages, queue state, delivery attempts, events, suppressions, migrations and domains. One worker atomically claims a due message with a bounded lease; only its lease owner can apply the observed SMTP result. An expired lease returns to `DEFERRED` with an immutable reason-coded event. This proves deterministic logical recovery, not process-kill safety or remote-delivery exactly-once semantics. PostgreSQL/object storage are deferred behind the same conceptual storage boundary; multi-node safety is not yet tested.
