"""Typed zero-dependency client for the Kujo Email v1 HTTP contract."""

from dataclasses import dataclass
import json
from typing import Any, Callable, Dict, List, Optional
from urllib import request, error


class KujoEmailError(RuntimeError):
    def __init__(self, code: str, status: int = 0, response: Optional[Dict[str, Any]] = None):
        super().__init__(code)
        self.code = code
        self.status = status
        self.response = response


@dataclass(frozen=True)
class Message:
    sender: str
    recipient: str
    kind: str
    subject: str
    text: str = ""
    consent_ref: str = ""
    html: str = ""
    to: Optional[List[str]] = None
    cc: Optional[List[str]] = None
    bcc: Optional[List[str]] = None
    reply_to: str = ""
    headers: Optional[List[Dict[str, str]]] = None
    attachments: Optional[List[Dict[str, str]]] = None
    tags: Optional[Dict[str, str]] = None
    metadata: Optional[Dict[str, str]] = None
    scheduled_epoch: int = 0
    route: str = ""
    ip_pool: str = ""

    def payload(self) -> Dict[str, Any]:
        if self.kind not in {"transactional", "critical_transactional", "notification", "subscription", "marketing"}:
            raise KujoEmailError("EMAIL_SDK_KIND_INVALID")
        recipients = self.to if self.to is not None else [self.recipient]
        if "@" not in self.sender or not recipients or any("@" not in address for address in recipients) or not self.subject or "\r" in self.subject or "\n" in self.subject:
            raise KujoEmailError("EMAIL_SDK_MESSAGE_INVALID")
        if self.kind in {"subscription", "marketing"} and not self.consent_ref:
            raise KujoEmailError("EMAIL_POLICY_CONSENT_REQUIRED")
        if not self.text and not self.html:
            raise KujoEmailError("EMAIL_SDK_MESSAGE_INVALID")
        value: Dict[str, Any] = {"kind": self.kind, "from": self.sender.lower().strip(), "to": [address.lower().strip() for address in recipients], "subject": self.subject}
        if self.text:
            value["text"] = self.text
        if self.html:
            value["html"] = self.html
        for name in ("cc", "bcc"):
            addresses = getattr(self, name)
            if addresses:
                value[name] = [address.lower().strip() for address in addresses]
        for name in ("reply_to", "headers", "attachments", "tags", "metadata", "route", "ip_pool"):
            field = getattr(self, name)
            if field:
                value[name] = field
        if self.scheduled_epoch:
            value["scheduled_epoch"] = self.scheduled_epoch
        if self.consent_ref:
            value["consent_ref"] = self.consent_ref
        return value


Transport = Callable[[str, str, Dict[str, str], bytes], tuple[int, bytes]]


class Client:
    def __init__(self, base_url: str, credential: str, transport: Optional[Transport] = None):
        base = base_url.rstrip("/")
        if not (base.startswith("https://") or base.startswith("http://127.0.0.1:") or base.startswith("http://localhost:")) or not credential:
            raise KujoEmailError("EMAIL_SDK_CLIENT_INVALID")
        self._base_url = base
        self._credential = credential
        self._transport = transport or self._urllib_transport

    @staticmethod
    def _urllib_transport(url: str, method: str, headers: Dict[str, str], body: bytes) -> tuple[int, bytes]:
        req = request.Request(url, data=body or None, headers=headers, method=method)
        try:
            with request.urlopen(req, timeout=30) as response:
                return response.status, response.read(8 * 1024 * 1024 + 1)
        except error.HTTPError as exc:
            return exc.code, exc.read(8 * 1024 * 1024 + 1)

    def _call(self, path: str, method: str, body: Optional[Dict[str, Any]] = None, headers: Optional[Dict[str, str]] = None) -> Dict[str, Any]:
        request_headers = {"Authorization": f"Bearer {self._credential}", **(headers or {})}
        raw = b""
        if body is not None:
            request_headers["Content-Type"] = "application/json"
            raw = json.dumps(body, separators=(",", ":"), sort_keys=True).encode("utf-8")
        status, response_body = self._transport(self._base_url + path, method, request_headers, raw)
        if len(response_body) > 8 * 1024 * 1024:
            raise KujoEmailError("EMAIL_SDK_RESPONSE_TOO_LARGE", status)
        try:
            payload = json.loads(response_body)
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise KujoEmailError("EMAIL_SDK_RESPONSE_INVALID", status) from exc
        if payload.get("schema") != "dev.kujolang.email.api.v1":
            raise KujoEmailError("EMAIL_SDK_RESPONSE_SCHEMA_INVALID", status, payload)
        if status < 200 or status >= 300 or not payload.get("ok"):
            code = payload.get("data", {}).get("result", {}).get("code", "EMAIL_SDK_REQUEST_FAILED")
            raise KujoEmailError(code, status, payload)
        return payload

    def send(self, message: Message, idempotency_key: str) -> Dict[str, Any]:
        if not idempotency_key or len(idempotency_key) > 200 or "\r" in idempotency_key or "\n" in idempotency_key:
            raise KujoEmailError("EMAIL_SDK_IDEMPOTENCY_KEY_INVALID")
        return self._call("/v1/messages", "POST", message.payload(), {"Idempotency-Key": idempotency_key})

    def trace(self, message_id: str) -> Dict[str, Any]:
        if not message_id.startswith("em_msg_"):
            raise KujoEmailError("EMAIL_SDK_MESSAGE_ID_INVALID")
        return self._call(f"/v1/messages/{message_id}/trace", "GET")
