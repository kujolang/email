# SDK reference

Kujo Email ships maintained zero-dependency clients for Kujo, Python and TypeScript. They share the complete v1 HTTP message model, bearer credential contract, stable schema check, multi-recipient submission semantics and body-free trace operation.

## Kujo

```kujo
from sdk.kujo.email import email_message_full, email_client, email_send, email_trace

let client := email_client("https://email.example.com",env("KUJO_EMAIL_CREDENTIAL"))
let message := email_message_full({
    "from":"billing@example.com","to":["customer@example.net"],
    "kind":"transactional","subject":"Receipt","text":"Thanks for your order",
    "html":"<p>Thanks for your order</p>"
})
let accepted := email_send(client,message,"order-123-receipt")
let trace := email_trace(client,accepted["response"]["data"]["result"]["message_id"])
```

`email_message_full` validates and canonicalizes the same model as the server, including recipient deduplication, headers, attachments, metadata and overrides. The positional `email_message` helper remains for simple single-recipient text messages. `email_send_request` exposes the canonical deterministic request plan for agents and offline tests. `email_send_with_transport` and `email_trace_with_transport` are interpreter-compatible fixture hooks; production calls use `email_send` and `email_trace`, which run on the default VM and call Kujo's bounded HTTP client directly.

## Python

```python
from kujo_email import Client, Message

client = Client("https://email.example.com", credential)
result = client.send(
    Message("billing@example.com", "customer@example.net", "transactional", "Receipt", "Thanks", html="<p>Thanks</p>", cc=["finance@example.net"]),
    "order-123-receipt",
)
```

The client supports Python 3.10+ and uses only the standard library.

## TypeScript

```typescript
import {KujoEmailClient} from "./sdk/typescript";

const client = new KujoEmailClient("https://email.example.com", credential);
const result = await client.send({
  from: "billing@example.com",
  to: ["customer@example.net"],
  cc: ["finance@example.net"],
  kind: "transactional",
  subject: "Receipt",
  text: "Thanks",
  html: "<p>Thanks</p>",
}, "order-123-receipt");
```

The source compiles under strict TypeScript 4.2+ with ES2020 and DOM libraries and has no package dependency.

## Failure contract

Python and TypeScript raise `KujoEmailError` with `code`, `status` and an optional canonical response. The Kujo SDK returns a dictionary with `ok`, `code`, `status` and `response`. All clients reject invalid message/header shapes locally, require the `dev.kujolang.email.api.v1` response schema and cap response bodies at 8 MiB where their transport exposes bytes directly.

Credentials are held in memory only and sent in the Authorization header. Do not place them in command-line arguments, source files, logs or test snapshots. The contract tests use fixture values and additionally exercise a real loopback API call through the Kujo VM without printing the credential.
