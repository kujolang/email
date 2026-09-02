import importlib.util
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("kujo_email", ROOT / "sdk/python/kujo_email.py")
module = importlib.util.module_from_spec(spec)
assert spec and spec.loader
spec.loader.exec_module(module)

calls = []
def transport(url, method, headers, body):
    calls.append((url, method, headers, body))
    if method == "POST":
        return 202, b'{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{"result":{"message_id":"em_msg_fixture"}}}'
    return 200, b'{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{"result":{"body_included":false}}}'

client = module.Client("https://email.example.test/", "fixture-secret", transport)
message = module.Message("Billing@Example.com", "Customer@Example.net", "transactional", "Receipt", "Thanks")
assert client.send(message, "order-123")["ok"] is True
assert calls[0][0] == "https://email.example.test/v1/messages"
assert calls[0][1] == "POST" and calls[0][2]["Idempotency-Key"] == "order-123"
assert b'"from":"billing@example.com"' in calls[0][3]
full = module.Message(
    "billing@example.com", "ignored@example.net", "transactional", "Complete", "plain",
    html="<p>html</p>", to=["to@example.net"], cc=["cc@example.org"], bcc=["bcc@example.edu"],
    reply_to="help@example.com", headers=[{"name": "X-Order-ID", "value": "1"}],
    attachments=[{"filename": "receipt.txt", "content_type": "text/plain", "content_base64": "cmVjZWlwdA=="}],
    tags={"purpose": "test"}, metadata={"order": "1"}, scheduled_epoch=100, ip_pool="transactional",
)
full_payload = full.payload()
assert full_payload["to"] == ["to@example.net"] and full_payload["cc"] == ["cc@example.org"] and full_payload["bcc"] == ["bcc@example.edu"]
assert full_payload["attachments"][0]["content_base64"] == "cmVjZWlwdA==" and full_payload["ip_pool"] == "transactional"
assert client.trace("em_msg_fixture")["ok"] is True and calls[1][1] == "GET"

for action, code in [
    (lambda: module.Message("bad", "b@example.net", "transactional", "x").payload(), "EMAIL_SDK_MESSAGE_INVALID"),
    (lambda: module.Message("a@example.com", "b@example.net", "marketing", "x").payload(), "EMAIL_POLICY_CONSENT_REQUIRED"),
    (lambda: client.send(message, "bad\nkey"), "EMAIL_SDK_IDEMPOTENCY_KEY_INVALID"),
    (lambda: client.trace("bad"), "EMAIL_SDK_MESSAGE_ID_INVALID"),
]:
    try:
        action()
        raise AssertionError(f"{code} was not raised")
    except module.KujoEmailError as exc:
        assert exc.code == code

bad = module.Client("https://email.example.test", "secret", lambda *args: (200, b"{}"))
try:
    bad.trace("em_msg_fixture")
    raise AssertionError("invalid schema accepted")
except module.KujoEmailError as exc:
    assert exc.code == "EMAIL_SDK_RESPONSE_SCHEMA_INVALID"

print("Python SDK tests: 12 passed")
