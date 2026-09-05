# HTTP API reference

The canonical contract is `openapi/email-v1.yaml`. Every JSON response uses
`dev.kujolang.email.api.v1`, includes a bounded `request_id`, and sets
`Cache-Control: no-store` plus `X-Content-Type-Options: nosniff`.

`server start` listens only on loopback and is the safe local development
surface. `server https-service` is a separately enabled native-TLS profile that
may bind a public interface. It preserves the same canonical handlers and
models; it is not a separate API implementation.

The HTTPS profile requires TLS 1.2 or newer, reloads and validates the
certificate/key pair for each accepted connection, caps worker count and
per-IP active/rate admission, applies session/read/write timeouts, permits one
HTTP/1.1 request per connection, rejects ambiguous framing and streams uploads
through a private fixed-memory spool. Its stable finite-run receipt conforms to
`schemas/https-service.schema.json`; drain/resume plans conform to
`schemas/https-service-control.schema.json`. It is disabled unless
`KUJO_EMAIL_ENABLE_HTTPS_SERVICE=1` and continues to report
`production_ready: false` until system-wide release gates pass.

After a TLS peer exceeds a read or absolute session deadline, the canonical
service receipt records `HTTPS_REQUEST_READ_TIMED_OUT` or
`HTTPS_SESSION_DEADLINE_EXCEEDED`. An HTTP 408 response is best effort because
some TLS stacks are no longer writable after a transport-level read timeout;
an orderly close without an application response does not weaken the internal
deadline decision.

## Authentication

Except for health, one-click unsubscribe and MTA-STS policy retrieval, requests
use `Authorization: Bearer <credential>`. Credentials are tenant-bound and
require the endpoint's exact scope. The API never accepts a request-selected
tenant. Missing/invalid/expired/revoked credentials return `401`; an otherwise
valid credential without the required scope returns `403`.

## Endpoints

| Method and path | Scope | Contract |
|---|---|---|
| `GET /health` | none | Local process health only; not production readiness. |
| `GET /v1/domains` | `email:domain:read` | Deterministically ordered tenant domain list. |
| `POST /v1/domains/health` | `email:domain:read` | One or all tenant domains with explicit readiness states and reason codes. |
| `GET /v1/queue/status` | `email:queue:read` | Body-free aggregate queue counts, attempts and next deadlines. |
| `POST /v1/events/query` | `email:events:read` | At most 200 immutable tenant events after a stable append cursor, optionally for one message. |
| `POST /v1/reputation/query` | `email:reputation:read` | Normalized state, snapshots and signals without private provider evidence. |
| `POST /v1/dns/plan` | `email:dns:read` | Pure deterministic manual-provider DNS plan from bounded request observations; no mutation. |
| `POST /v1/doctor` | `email:doctor:read` | Tenant-scoped, non-deep, read-only readiness projection; canonical full diagnostics remain `kujo doctor email --json`. |
| `PUT /v1/blobs` | `email:blob:write` | Preflight-authorized, idempotent raw attachment upload streamed into private storage. Requires `Idempotency-Key`, `X-Kujo-Filename`, `Content-Type`, and a 1..20 MiB body. |
| `POST /v1/messages` | `email:send:transactional` or `email:send:marketing`; optional overrides require their own scopes | Idempotent, suppression-first bounded multi-recipient submission. Requires `Idempotency-Key`. |
| `GET /v1/messages/{message_id}/trace` | `email:message:read-own` | Tenant-bound body-free lifecycle trace. |
| `POST /v1/suppressions/check` | `email:suppression:check` | Deterministic suppression decision. |
| `POST /v1/suppressions/remove` | `email:suppression:remove` | Privileged removal with mandatory audit reason. |
| `POST /v1/feedback/{report_type}` | `email:feedback:ingest` | Bounded DSN, complaint ARF, RFC 9991 failure, TLS-RPT or RFC 9990 aggregate normalization and persistence. |
| `POST /v1/unsubscribe/{token}` | capability token | Exact RFC 8058 one-click POST; idempotent suppression. |
| `GET /.well-known/mta-sts.txt` | none | Host-bound deterministic MTA-STS policy when configured. |

The public one-click endpoint validates only the capability token hash and the
exact RFC 8058 POST shape. Signing-key management is deliberately absent from
the application API: operators use the plan/apply CLI with filesystem
capabilities. Bulk submission requires one tenant `ACTIVE` managed unsubscribe
key. The accepted link records that exact key ID, so a later activation cannot
change a queued message's headers or URL. Grace-key retirement fails closed
while any queued, sending or deferred message still references it.

## Message submission

`POST /v1/messages` accepts the complete `schemas/message-submit.schema.json`
contract: To/CC/BCC, Reply-To, text and/or HTML, bounded permitted headers,
attachments, tags, metadata, scheduling, and explicitly authorized route/IP-pool
overrides. Recipients are normalized and deduplicated with To, then CC, then BCC
precedence. One immutable parent submission and one independently traceable queue
message per recipient are created atomically. BCC recipients are envelope-only and
never appear in generated headers.

The idempotency key is bound to a canonical SHA-256 digest of the normalized
request, including attachment content digests. An exact replay returns the
original submission. Reusing the key with a different request returns `409`
and `EMAIL_IDEMPOTENCY_CONFLICT` without changing blobs, messages, or queues.

Bodies and decoded attachments are stored as private content-addressed blobs.
With an explicitly initialized `KUJO_EMAIL_SHARED_BLOB_DIR`, every submission
surface uses the tenant-partitioned shared-filesystem backend and persists its
opaque `blob:sha256:` reference; API responses still expose neither storage
paths nor content.
An attachment is exactly one of an inline `filename`/`content_type`/
`content_base64` object or an `upload_id` returned by `PUT /v1/blobs`.
Uploaded blobs are tenant-bound, expire after one hour while available, and can
be consumed only by one stable parent submission. An exact replay of that
submission may reuse the consumed identity; a different submission cannot.
Delivery builds deterministic multipart MIME through bounded file-range streaming,
signs the exact streamed body, writes a mode-0600 SMTP artifact, and streams that
artifact over TCP/TLS. SMTP acceptance means remote acceptance, not inbox placement.
JSON requests retain the 8 MiB complete-request limit. Larger attachments use
`PUT /v1/blobs`, whose authorization callback runs before body intake and whose
fixed 64 KiB stream buffer never places the complete body in Kujo or agent
context. Declared or actual overflow returns `413`; interrupted private spools
are collected only through the age-gated exact-plan artifact lifecycle.

## Blob upload

`PUT /v1/blobs` accepts a raw request body, not JSON. The credential must have
`email:blob:write`. Filename, media type, idempotency key, declared size, and
credential are validated before a spool file is created. Success conforms to
`schemas/blob-upload.schema.json` and returns a body-free SHA-256/size receipt
plus an opaque `em_upload_…` identifier. An exact replay returns `200`; a new
upload returns `201`; changing content or metadata under the same idempotency
key returns `409`. Publication is atomic and no-replace, with directory and
inode verification before the database row becomes available.

## Feedback request

`report_type` is one of `dsn`, `arf`, `dmarc-failure`, `tls-rpt` or `dmarc`. The request is
`application/json` and conforms to `schemas/feedback-ingest.schema.json`:

```json
{
  "artifact_base64": "<canonical standard base64>",
  "format": "gzip",
  "observed_epoch": 1788134400
}
```

DSN and ARF use `text`; TLS-RPT uses `json`; DMARC uses `xml`, `gzip` or `zip`.
`observed_epoch` is optional and feeds deterministic reputation evidence for
eligible complaint/bounce facts. Encoded and decoded inputs are independently
bounded. ZIP must contain exactly one safe regular `.xml` entry. Unknown
fields, tenant overrides, non-canonical base64, invalid UTF-8, unsafe archives,
message/recipient mismatches and cross-tenant domains fail before mutation.

New reports return `201`; intrinsic idempotent replay returns `200`; identity
conflicts return `409`. Ordinary responses never contain raw artifacts or a
plaintext complaint recipient. Original evidence is content-addressed and
stored mode 0600.

## Stable failure classes

The `data.result.code` field is authoritative. HTTP status communicates the
class: `400` malformed JSON, `401` authentication, `403` scope, `404` absent or
unknown resource/type, `409` identity conflict, `413` size limit, `415` media
type and `422` deterministic validation/policy/binding denial. Error payloads
never contain credential secrets or raw report content.
