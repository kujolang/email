# Kujo Email Python SDK

Zero-dependency Python 3.10+ client for the Kujo Email v1 HTTP API.

```python
from kujo_email import Client, Message

client = Client("https://email.example.com", credential)
result = client.send(
    Message("billing@example.com", "customer@example.net", "transactional", "Receipt", "Thanks"),
    "order-123-receipt",
)
```

Credentials remain in memory and are sent only through the authorization
header. See the repository `docs/SDK.md` for the complete contract.
