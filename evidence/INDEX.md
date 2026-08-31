# Evidence index

| Evidence | Result | Path/reference |
|---|---|---|
| PackWrite package | valid, 0 warnings | `agent/` |
| Loop Engineering iterations 001–003 | Kujo/tests/PackWrite passed; generated-evidence trailing whitespace caused repeated diff-gate block and was normalized afterward | `.loop-engineering/iterations/` |
| Spec validation | valid, strict, 0 warnings | `specs/email-v1.spec.json` |
| Kujo parse/check | pass | Muzzle verify log and Loop gate log |
| Deterministic core tests | 17 pass, including DNS-auth, TLS-readiness, queue-result and lease-recovery fixtures | `tests/core_test.kujo` |
| Local integration | 45 pass including scoped credential plan/apply/mode-0600 secret output/list/revocation, idempotency, DKIM lifecycle, lease ownership/recovery and hard-bounce suppression | `tests/integration.sh` |
| Authenticated HTTP API | 35 pass including stable API schema, authentication, scope denial, idempotent replay, tenant-scoped body-free trace, automatic one-click unsubscribe/suppression, unknown-field/content-type rejection, credential revocation and oversized-body rejection | `tests/api_integration.sh` |
| Eval | 31/31 pass, including Reputation Guard/warmup/IP pools, API authentication, SMTP/open-relay, inbound/outbound interoperability, MIME, DSN/ARF, SPF/DMARC and unsubscribe gates | `.eval-results/summary.json` |
| Kujo DNS runtime | bounded MX/TXT/PTR/TLSA, DNSSEC proof and capability tests pass | `kujolang/kujo` commit `5d9fdc2` |
| Kujo TLS runtime | verified client/server/STARTTLS round trip, stream-consumption and capability tests pass | `kujolang/kujo` commit `32df023` |
| Kujo HTTP runtime | interpreter and VM cap inbound request bodies at 8 MiB before route dispatch; exact-limit/overflow and route tests pass | `kujolang/kujo` commit `7e3cd9d` |
| SMTP wire contracts | 21 assertions for multiline/partial replies, enhanced classification, bounds, list-header allowlisting/injection rejection, dot stuffing and deterministic serialization/plans | `tests/smtp_test.kujo` |
| Inbound SMTP contract | 28 assertions for sequencing, TLS/AUTH reset, relay separation, MAIL SIZE/BODY, command/DATA limits, dot unstuffing and evidence hashing | `tests/inbound_smtp_test.kujo`, `schemas/smtp-session.schema.json` |
| Inbound SMTP interoperability | 23 independent `smtplib` checks cover TCP/STARTTLS, declared bounds, actual external-relay/cross-tenant denial, local delivery, peer attribution, mode-0600 raw evidence and body-free CLI metadata | `tests/inbound_smtp_interop.sh`, `src/smtp_server.kujo`, `schemas/inbound-message.schema.json` |
| Open relay release gate | 9 negative scenarios deny unauthenticated external relay, forged/null senders, mixed recipients, reset/auth/XCLIENT bypass and cleartext submission | `tests/open_relay_test.kujo` |
| Bounded MIME parser | 19 checks cover multipart metadata, body-free hashes, header/part/nesting floods, duplicate security headers, unsafe filenames, strict terminators and encoding allowlist | `src/mime.kujo`, `tests/mime_test.kujo`, `schemas/mime-message.schema.json` |
| MIME interoperability | 16 comparisons against Python's standard-library email parser for media type, part and attachment counts plus body-free and unsafe-filename policy | `tests/mime_interop.py`, `tests/mime_parse_fixture.kujo` |
| DSN/ARF normalization | 23 checks cover multi-recipient bounce classes, suppression actions, enhanced statuses, required/duplicate fields, privacy-hashed complaint recipients and IPv4/IPv6 source validation | `src/feedback.kujo`, `tests/feedback_test.kujo`, `schemas/bounce.schema.json`, `schemas/complaint.schema.json` |
| SPF/DMARC policy analysis | 33 checks cover conflicts, mechanism/tag syntax, IP/CIDR and DNS lookup bounds, unresolved recursion, policy bounds and strict/relaxed alignment | `src/auth_policy.kujo`, `tests/auth_policy_test.kujo`, `schemas/spf-analysis.schema.json`, `schemas/dmarc-analysis.schema.json` |
| Reputation Guard, warmup and IP pools | 31 unit plus 77 persistent CLI integration checks cover normalized ppm/velocity metrics, explainable thresholds, enforced rate/concurrency/quarantine/warmup ceilings, manual quarantine, conservative recovery, validated addresses, deterministic pool isolation/assignment/acceptance and route evidence | `src/reputation.kujo`, `src/main.kujo`, `tests/reputation_test.kujo`, `schemas/reputation.schema.json`, `schemas/warmup.schema.json`, `schemas/ip-pool.schema.json`, `tests/integration.sh` |
| SMTP interoperability | 21 checks prove Kujo client -> independent Python fixture, verified TLS 1.3, STARTTLS/post-upgrade EHLO, active-selector DKIM and one-click headers on wire, bounded DATA, remote acceptance, body-free output and downgrade refusal | `tests/smtp_interop.sh`, `tests/smtp_fixture.py` |
| One-click unsubscribe | 24 unit checks plus API/SMTP paths cover signed recipient-bound opaque URLs, HTTPS/origin policy, exact bounded POST, immediate idempotent suppression, trace events and independently observed signed list headers | `src/unsubscribe.kujo`, `tests/unsubscribe_test.kujo`, `tests/api_integration.sh`, `tests/smtp_interop.sh`, `schemas/unsubscribe.schema.json` |
| DKIM canonicalization/signing | 16 Kujo assertions plus 3 independent checks prove relaxed canonicalization, RFC empty-body SHA-256, RSA-SHA256 signing, From coverage, public DNS encoding/matching, tamper failure, OpenSSL signature verification and independent body hashing | `src/dkim.kujo`, `tests/dkim_test.kujo`, `tests/dkim_test.sh` |
| Muzzle verification | final success | `.muzzle/reports/verify-1788150479760-bda9c950139a46c192dbc83a742792ea.md` (local generated evidence) |
| Fence | pass, 0 violations | `fence.toml`; command evidence in session/RunLedger note |
| Workcell | isolated no-network hostile SMTP/MIME pass (6 policy, 9 relay, 19 MIME); five-file manifest verified offline | local run `wc-21f3915ee14545d28b06f94c5d57e127` and `workcell.json` |
| RunLedger | in progress | `2026-08-31-codex-kujo-email-v1-foundation-001` |

The Workcell fixture now executes the actual deterministic SMTP open-relay and hostile MIME suites with no network, bounded CPU/memory/PIDs/time and a read-only root. This is adversarial fixture evidence, not coverage-guided fuzzing. Live Email DNS/TLS commands and the loopback API consume tested Kujo runtime primitives. Logical queue lease-expiry recovery is tested, but production SMTP, coverage-guided fuzzing, live deliverability, process-kill/ambiguous-outbound recovery and performance evidence do not exist and are explicitly incomplete in `docs/PRODUCTION_READINESS.md`.
