# Security model

## Threat model

Assets are tenant data, credentials, DKIM keys, queue integrity, sending reputation, DNS state and recipient privacy. Trust boundaries include Internet SMTP, submission/API/MCP credentials, DNS/provider APIs, relay/provider feedback, webhook destinations, storage and operator processes.

Threats include open relay, credential/key theft, cross-tenant access, DNS takeover/misconfiguration, SMTP/MIME parser exploit, slowloris and resource exhaustion, queue flooding, attachment/decompression bombs, SSRF/DNS rebinding, command/path/log injection, secret leakage, TLS downgrade/certificate mismatch, replay/forged webhooks, unauthorized unsuppression, reputation poisoning, provider credential abuse and supply-chain compromise.

Implemented controls include deterministic relay denial in the SMTP state contract, authenticated submission gate, bounded and partial-read-safe SMTP replies, header-injection rejection, dot stuffing, byte-accurate message/reply limits, mandatory exact STARTTLS advertisement, certificate/hostname verification, post-upgrade EHLO, downgrade refusal, RFC 6376 relaxed DKIM canonicalization, RFC 8301 RSA-SHA256-only signing, mandatory From coverage, pre-queue suppression, fail-closed message-kind/consent/unsubscribe policy, stable reason codes, SQLite transactions/WAL, idempotent submission identity, scoped MCP manifest, private state exclusion, body-free trace, loopback-only fixture delivery and readiness gates that block Internet SMTP/DKIM integration. HTTP credentials are tenant-bound, bcrypt-hashed, expirable, revocable, scope-checked and created through explicit plan/apply; the one-time secret is written to a mode-0600 file and never enters machine output. HTTP request bodies are capped in Kujo core before route dispatch, sender domains are tenant-authorized and trace/suppression reads are tenant-scoped.

DKIM selector rotation is fail-closed: new 2048-bit keys are written atomically at mode 0600, only public DNS values/fingerprints enter machine output, exact DNS matching is required before activation, previous active keys enter grace, and retirement requires a persisted audit reason. Outbound serialization refuses to proceed without exactly one active selector and reads the private key only for signing; normal delivery output contains only selector/fingerprint/body hash. Test-only DNS observations require an explicit environment gate.

Incomplete controls: no production SMTP network listener/scheduler, MIME parser, webhook dispatcher, public HTTPS endpoint, concurrent API serving, DKIM inbound verifier/live backup-restore proof, complete cross-tenant authorization campaign, fuzz campaign or SMTP/MIME Workcell hostile-input proof. Therefore the current build is a foundation and must not face the Internet.

## Abuse model

Authentication alone does not make an authorized sender safe. The design requires per-key/tenant/domain/destination quotas, new-credential ceilings, velocity anomaly checks, complaint/bounce-triggered throttling, From-domain enforcement, pool isolation and auditable revocation. Only deterministic Guard transition policy is implemented; enforcement counters and operator workflow are incomplete.
