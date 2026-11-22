# MCP server

Kujo Email ships a runnable Kujo-native MCP HTTP adapter at `mcp/server.kujo`.
It is a local agent boundary, not a second Email implementation: every tool
delegates to the canonical authenticated Email API, so tenant ownership,
conditional scopes, message validation, suppression and idempotency remain
authoritative in one place.

## Start

Start the Email API and create a dedicated least-privilege credential:

```bash
export KUJO_EMAIL_STATE_DIR=.email
./bin/kujo-email credential create \
  --name application-agent \
  --scopes email:send:transactional,email:message:read-own,email:suppression:check,email:domain:read,email:reputation:read,email:queue:read,email:events:read,email:dns:read,email:doctor:read \
  --secret-output-file .email/application-agent.secret \
  --apply
./bin/kujo-email server start --host 127.0.0.1 --port 8082
./bin/kujo-email-mcp \
  --host 127.0.0.1 \
  --port 8942 \
  --api-base-url http://127.0.0.1:8082 \
  --credential-file .email/application-agent.secret
```

The MCP listener refuses non-loopback binds. The upstream must be HTTPS or an
explicit loopback HTTP URL. The credential must be a regular, non-symlink,
mode-0600 file between 20 and 4096 bytes; its value is never printed. Requests
are application-capped at 256 KiB on top of Kujo's bounded HTTP runtime, remote
responses are capped at 1 MiB, redirects are disabled, and non-loopback HTTPS
uses DNS pinning plus private-network denial. POST requests require JSON, an
exact loopback Host header and no browser Origin header, preventing a website
from driving the local agent credential through DNS rebinding or cross-site
requests. Use a separate MCP process and credential for each permission profile.

## Endpoints and envelopes

- `GET /mcp/v1/health`
- `POST /mcp/v1/tools/list`
- `POST /mcp/v1/tools/call`

POST bodies use JSON-RPC 2.0 envelopes. Tool results use
`dev.kujolang.email.mcp-tool-result.v1`; errors have stable JSON-RPC codes and
an Email reason code in `error.data.code`. The complete machine manifest is
`mcp/mcp.manifest.json`, and the result schema is
`schemas/mcp-tool-result.schema.json`.

Implemented tools:

- `email.send` — requires `email:send:transactional`; marketing, route and IP
  pool requests still require their conditional API scopes.
- `email.message.trace` — requires `email:message:read-own` and returns no body.
- `email.suppression.check` — requires `email:suppression:check`.
- `email.domain.list` and `email.domain.health` — require
  `email:domain:read`; health returns deterministic readiness reason codes.
- `email.reputation.get` — requires `email:reputation:read` and excludes raw
  provider evidence.
- `email.queue.status` — requires `email:queue:read` and returns aggregate
  tenant state without message content.
- `email.events.query` — requires `email:events:read`; pages are bounded to 200
  immutable events and use an append-only integer cursor.
- `email.dns.plan` — requires `email:dns:read`; it accepts bounded current DNS
  observations and returns a deterministic manual-provider plan without applying it.
- `email.doctor` — requires `email:doctor:read`; it is a read-only tenant
  projection of the same readiness gates. `kujo doctor email --json` remains the
  canonical full Doctor contract and `--deep` is intentionally unavailable to MCP.

Example:

```json
{
  "jsonrpc":"2.0",
  "id":"order-123",
  "params":{
    "name":"email.send",
    "arguments":{
      "idempotency_key":"order-123-receipt",
      "kind":"transactional",
      "from":"billing@example.com",
      "to":["customer@example.net"],
      "subject":"Receipt",
      "text":"Thanks for your order"
    }
  }
}
```

Feedback ingestion, DNS mutation, key rotation, suppression removal and tenant
administration are deliberately not present. Unknown domains and messages are
reported as absent rather than disclosing another tenant's state.
