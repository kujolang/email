# Kujo Email TypeScript SDK

Typed zero-dependency client for modern browsers and patched Node.js versions matching `package.json` engines. The repository default is Node.js 26.12.1 (`.nvmrc`).

```typescript
import {KujoEmailClient} from "@kujolang/email";

const client = new KujoEmailClient("https://email.example.com", credential);
const result = await client.send({
  from: "billing@example.com",
  to: "customer@example.net",
  kind: "transactional",
  subject: "Receipt",
  text: "Thanks",
}, "order-123-receipt");
```

Credentials remain in memory and are sent only through the authorization
header. See the repository `docs/SDK.md` for the complete contract.
