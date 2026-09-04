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

Python and TypeScript raise `KujoEmailError` with `code`, `status` and an optional canonical response. The Kujo SDK returns a dictionary with `ok`, `code`, `status` and `response`. All clients reject invalid message/header shapes locally, require the `dev.kujolang.email.api.v1` response schema and cap response bodies at 8 MiB where their transport exposes bytes directly.

Credentials are held in memory only and sent in the Authorization header. Do not place them in command-line arguments, source files, logs or test snapshots. The contract tests use fixture values and additionally exercise a real loopback API call through the Kujo VM without printing the credential.
