# Kujo Email v1 Master

Mission: implement the complete MEGA_PROMPT.md mandate as a Kujo-native, deterministic, agent-first, fail-closed self-hosted email infrastructure primitive. The original mandate and requirement IDs R01–R76 remain authoritative.

## Architecture
Control plane and data plane share canonical versioned domain models and immutable events. SQLite/WAL is the single-node durable backend behind a storage interface. SMTP, HTTP, DNS, relay, feedback, webhook, blob, and provider integrations are bounded adapters. Local mode denies external delivery by default.

## Contract rules
- Deterministic protocol, policy, suppression, retry, reputation, DNS, and machine output.
- No LLM in correctness or security paths.
- No production claims without evidence.
- Kujo source first; generic runtime gaps follow the Capability Gap Protocol.
- Every feature records Triple-Win impact.

## Required artifacts
Architecture, product/agent contracts, RFC/provider matrices, gap report, threat and abuse models, data models, API/CLI/SDK/MCP contracts, work breakdown, Eval/load/migration/operations plans, acceptance criteria, traceability matrix, evidence index, limitations and readiness assessment.
