# SDK reference

Kujo Email ships maintained zero-dependency clients for Kujo, Python and TypeScript. They share the complete v1 HTTP message model, bearer credential contract, stable schema check, multi-recipient submission semantics and body-free trace operation.

## Reproducible packages

Run `make sdk-packages` to produce the Python wheel, normalized source archive
and npm package under `dist/sdk`, or set `SDK_DIST` to an empty output
directory. The builder stages source outside the repository, fixes timestamps
through `SOURCE_DATE_EPOCH`, sorts and normalizes the Python sdist, and emits a
versioned JSON receipt containing only artifact names, sizes and SHA-256
digests. Repeated builds are required to be byte-identical. The release gate
installs both package formats into isolated consumers and validates
`schemas/sdk-packages.schema.json`; it does not publish to PyPI or npm.

## Kujo

```kujo
from sdk.kujo.email import email_message_full, email_client, email_blob_upload, email_send, email_trace

let client := email_client("https://email.example.com",env("KUJO_EMAIL_CREDENTIAL"))
let uploaded := email_blob_upload(client,"receipt.pdf","receipt.pdf","application/pdf","order-123-file")
let message := email_message_full({
    "from":"billing@example.com","to":["customer@example.net"],
    "kind":"transactional","subject":"Receipt","text":"Thanks for your order",
    "html":"<p>Thanks for your order</p>",
    "attachments":[{"upload_id":uploaded["response"]["data"]["result"]["upload_id"]}]
})
let accepted := email_send(client,message,"order-123-receipt")
let trace := email_trace(client,accepted["response"]["data"]["result"]["message_id"])
```

`email_message_full` validates and canonicalizes the same model as the server, including recipient deduplication, inline or uploaded attachment references, metadata and overrides. `email_blob_upload` uses Kujo's bounded streaming file client; `email_blob_upload_request` and `email_blob_upload_with_transport` expose deterministic plan/fixture hooks without materializing content. The positional `email_message` helper remains for simple single-recipient text messages. `email_send_request` exposes the canonical deterministic request plan for agents and offline tests. Production calls run on the default VM and use Kujo's bounded HTTP clients directly.

## Python

```python
from kujo_email import Client, Message

client = Client("https://email.example.com", credential)
uploaded = client.upload_blob("receipt.pdf", "receipt.pdf", "application/pdf", "order-123-file")
result = client.send(
    Message("billing@example.com", "customer@example.net", "transactional", "Receipt", "Thanks", html="<p>Thanks</p>", cc=["finance@example.net"], attachments=[{"upload_id": uploaded["data"]["result"]["upload_id"]}]),
    "order-123-receipt",
)
```

The `kujo-email` distribution exports the `kujo_email` module. The client
supports Python 3.10+ and uses only the standard library. File
uploads use `O_NOFOLLOW` where available, require a regular 1..20 MiB file and
stream the open descriptor through `http.client` with an exact Content-Length.

## TypeScript

```typescript
import {KujoEmailClient} from "./sdk/typescript";

const client = new KujoEmailClient("https://email.example.com", credential);
const attachment = new Blob(["receipt fixture"], {type: "application/pdf"});
const uploaded = await client.uploadBlob(attachment, "receipt.pdf", "application/pdf", "order-123-file");
const result = await client.send({
  from: "billing@example.com",
  to: ["customer@example.net"],
  cc: ["finance@example.net"],
  kind: "transactional",
  subject: "Receipt",
  text: "Thanks",
  html: "<p>Thanks</p>",
  attachments: [{uploadId: (uploaded.data as any).result.upload_id}],
}, "order-123-receipt");
```

The `@kujolang/email` package publishes CommonJS JavaScript plus declarations,
compiles under strict TypeScript 4.2+ with ES2020 and DOM libraries, and has no
package dependency. `uploadBlob` sends the `Blob` directly through `fetch`,
validates the 1..20 MiB contract and never converts it to Base64. Fetch owns the
`Content-Length` header so the client remains compatible with browser
forbidden-header policy.

## Failure contract

The default transports refuse redirects with `EMAIL_SDK_REDIRECT_DENIED`.
Python and TypeScript validate the parsed base URL, permitting plaintext HTTP
only for exact loopback hosts and rejecting userinfo, query strings, fragments
and control characters. Kujo rejects those ambiguous URL components as well.
TypeScript bounds response intake to 8 MiB with a 30-second deadline through
the end of the stream; Python bounds reads to 8 MiB and uses socket timeouts.
Kujo requests explicitly cap responses at 1 MiB and disable redirects.
Custom transports remain trusted caller code and must honor these constraints.

Kujo callback injection (`*_with_transport`) is verified in both engines with
the runtime fixes `c3522a8` and `114a5a9`. Published Kujo 1.3.1 predates those
fixes; select a build with the documented source/binary provenance in
`docs/KUJO_CAPABILITY_GAPS.md`. The original reproducer remains historical
evidence, not a current interpreter-only restriction.

All constructors require a nonempty printable ASCII credential without spaces
or controls. Invalid credentials and non-string base URLs return
`EMAIL_SDK_CLIENT_INVALID` before transport without including input values.
Credentials are never trimmed or repaired. Python and the default TypeScript
transport reject malformed UTF-8 JSON responses as `EMAIL_SDK_RESPONSE_INVALID`;
valid Unicode is preserved, including multibyte text split across network chunks.

Python and TypeScript raise `KujoEmailError` with `code`, `status` and an optional canonical response. The Kujo SDK returns a dictionary with `ok`, `code`, `status` and `response`. All clients reject invalid message/header shapes locally, require the `dev.kujolang.email.api.v1` response schema and cap response bodies at 8 MiB where their transport exposes bytes directly.

Credentials are held in memory only and sent in the Authorization header. Do not place them in command-line arguments, source files, logs or test snapshots. The contract tests use fixture values and additionally exercise a real loopback API call through the Kujo VM without printing the credential.
