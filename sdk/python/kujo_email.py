"""Typed zero-dependency client for the Kujo Email v1 HTTP contract."""

__version__ = "0.1.0"

from dataclasses import dataclass
import http.client
import json
import os
import re
import stat
from typing import Any, BinaryIO, Callable, Dict, List, Optional
from urllib import request, error
from urllib.parse import urlsplit


class KujoEmailError(RuntimeError):
    def __init__(self, code: str, status: int = 0, response: Optional[Dict[str, Any]] = None):
        super().__init__(code)
        self.code = code
        self.status = status
        self.response = response


class _DenyRedirect(request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def _invalid_json_constant(value: str) -> None:
    raise ValueError("non-JSON numeric constant")


def _canonical_address(value: str) -> str:
    cleaned = value.strip()
    local, separator, domain = cleaned.rpartition("@")
    return f"{local}@{domain.lower()}" if separator and local and domain else cleaned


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
        value: Dict[str, Any] = {"kind": self.kind, "from": _canonical_address(self.sender), "to": [_canonical_address(address) for address in recipients], "subject": self.subject}
        if self.text:
            value["text"] = self.text
        if self.html:
            value["html"] = self.html
        for name in ("cc", "bcc"):
            addresses = getattr(self, name)
            if addresses:
                value[name] = [_canonical_address(address) for address in addresses]
        for name in ("reply_to", "headers", "attachments", "tags", "metadata", "route", "ip_pool"):
            field = getattr(self, name)
            if field:
                value[name] = _canonical_address(field) if name == "reply_to" else field
        if self.scheduled_epoch:
            value["scheduled_epoch"] = self.scheduled_epoch
        if self.consent_ref:
            value["consent_ref"] = self.consent_ref
        return value


Transport = Callable[[str, str, Dict[str, str], bytes], tuple[int, bytes]]
FileTransport = Callable[[str, str, Dict[str, str], BinaryIO, int], tuple[int, bytes]]


class Client:
    def __init__(self, base_url: str, credential: str, transport: Optional[Transport] = None, file_transport: Optional[FileTransport] = None):
        # Reject unsafe bearer material before HTTP libraries can reflect it in
        # header-validation errors. Do not normalize or echo credentials.
        if not isinstance(base_url, str) or not isinstance(credential, str) or not credential or re.search(r"[^\x21-\x7e]", credential):
            raise KujoEmailError("EMAIL_SDK_CLIENT_INVALID")
        base = base_url.rstrip("/")
        try:
            parsed = urlsplit(base)
            valid_port = parsed.port is None or 1 <= parsed.port <= 65535
            safe = parsed.scheme == "https" or (parsed.scheme == "http" and parsed.hostname in {"127.0.0.1", "localhost", "::1"})
        except ValueError:
            raise KujoEmailError("EMAIL_SDK_CLIENT_INVALID") from None
        if not safe or not parsed.hostname or not valid_port or parsed.username or parsed.password or parsed.query or parsed.fragment or any(ord(char) < 33 or ord(char) == 127 or char == "\\" for char in base) or not credential:
            raise KujoEmailError("EMAIL_SDK_CLIENT_INVALID")
        self._base_url = base
        self._credential = credential
        self._transport = transport or self._urllib_transport
        self._file_transport = file_transport or self._http_file_transport

    @staticmethod
    def _urllib_transport(url: str, method: str, headers: Dict[str, str], body: bytes) -> tuple[int, bytes]:
        req = request.Request(url, data=body or None, headers=headers, method=method)
        try:
            with request.build_opener(_DenyRedirect()).open(req, timeout=30) as response:
                return response.status, response.read(8 * 1024 * 1024 + 1)
        except error.HTTPError as exc:
            with exc:
                if 300 <= exc.code < 400:
                    raise KujoEmailError("EMAIL_SDK_REDIRECT_DENIED", exc.code) from None
                return exc.code, exc.read(8 * 1024 * 1024 + 1)
        except (OSError, http.client.HTTPException):
            raise KujoEmailError("EMAIL_SDK_TRANSPORT_ERROR") from None

    @staticmethod
    def _http_file_transport(url: str, method: str, headers: Dict[str, str], body: BinaryIO, size: int) -> tuple[int, bytes]:
        parsed = urlsplit(url)
        if parsed.scheme not in {"http", "https"} or not parsed.hostname or parsed.username or parsed.password or parsed.fragment:
            raise KujoEmailError("EMAIL_SDK_UPLOAD_URL_INVALID")
        connection_type = http.client.HTTPSConnection if parsed.scheme == "https" else http.client.HTTPConnection
        connection = connection_type(parsed.hostname, parsed.port, timeout=30)
        path = parsed.path or "/"
        if parsed.query:
            path += "?" + parsed.query
        def admitted_chunks():
            remaining = size
            while remaining:
                chunk = body.read(min(65536, remaining))
                if not chunk:
                    raise KujoEmailError("EMAIL_SDK_BLOB_SIZE_INVALID")
                remaining -= len(chunk)
                yield chunk
        try:
            connection.request(method, path, body=admitted_chunks(), headers={**headers, "Content-Length": str(size)})
            response = connection.getresponse()
            return response.status, response.read(8 * 1024 * 1024 + 1)
        except (OSError, http.client.HTTPException):
            raise KujoEmailError("EMAIL_SDK_TRANSPORT_ERROR") from None
        finally:
            connection.close()

    @staticmethod
    def _decode_response(status: int, response_body: bytes) -> Dict[str, Any]:
        if 300 <= status < 400:
            raise KujoEmailError("EMAIL_SDK_REDIRECT_DENIED", status)
        if len(response_body) > 8 * 1024 * 1024:
            raise KujoEmailError("EMAIL_SDK_RESPONSE_TOO_LARGE", status)
        try:
            # Match the other SDKs: strict UTF-8, optional UTF-8 BOM, JSON
            # numbers only. json.loads(bytes) otherwise auto-detects UTF-16/32.
            payload = json.loads(response_body.decode("utf-8-sig"), parse_constant=_invalid_json_constant)
        except (UnicodeDecodeError, ValueError, RecursionError):
            raise KujoEmailError("EMAIL_SDK_RESPONSE_INVALID", status) from None
        if not isinstance(payload, dict) or payload.get("schema") != "dev.kujolang.email.api.v1" or type(payload.get("ok")) is not bool:
            raise KujoEmailError("EMAIL_SDK_RESPONSE_SCHEMA_INVALID", status, payload if isinstance(payload, dict) else None)
        if status < 200 or status >= 300 or not payload.get("ok"):
            data = payload.get("data")
            result = data.get("result") if isinstance(data, dict) else None
            code = result.get("code") if isinstance(result, dict) else None
            if not isinstance(code, str) or re.fullmatch(r"[A-Z][A-Z0-9_]{0,127}", code) is None:
                code = "EMAIL_SDK_REQUEST_FAILED"
            raise KujoEmailError(code, status, payload)
        return payload

    def _call(self, path: str, method: str, body: Optional[Dict[str, Any]] = None, headers: Optional[Dict[str, str]] = None) -> Dict[str, Any]:
        request_headers = {"Authorization": f"Bearer {self._credential}", **(headers or {})}
        raw = b""
        if body is not None:
            request_headers["Content-Type"] = "application/json"
            raw = json.dumps(body, separators=(",", ":"), sort_keys=True).encode("utf-8")
        status, response_body = self._transport(self._base_url + path, method, request_headers, raw)
        return self._decode_response(status, response_body)

    def upload_blob(self, input_path: str, filename: str, content_type: str, idempotency_key: str) -> Dict[str, Any]:
        if not filename or len(filename) > 255 or any(character in filename for character in ("/", "\\", "\r", "\n")):
            raise KujoEmailError("EMAIL_SDK_BLOB_FILENAME_INVALID")
        if not content_type or "/" not in content_type or "\r" in content_type or "\n" in content_type:
            raise KujoEmailError("EMAIL_SDK_BLOB_CONTENT_TYPE_INVALID")
        if not idempotency_key or len(idempotency_key) > 200 or "\r" in idempotency_key or "\n" in idempotency_key:
            raise KujoEmailError("EMAIL_SDK_IDEMPOTENCY_KEY_INVALID")
        # A FIFO must not block in open() before fstat can reject it.
        flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0)
        if hasattr(os, "O_NOFOLLOW"):
            flags |= os.O_NOFOLLOW
        try:
            descriptor = os.open(input_path, flags)
        except (OSError, TypeError, ValueError) as exc:
            raise KujoEmailError("EMAIL_SDK_BLOB_FILE_INVALID") from exc
        try:
            metadata = os.fstat(descriptor)
            if not stat.S_ISREG(metadata.st_mode):
                raise KujoEmailError("EMAIL_SDK_BLOB_FILE_INVALID")
            if metadata.st_size < 1 or metadata.st_size > 20 * 1024 * 1024:
                raise KujoEmailError("EMAIL_SDK_BLOB_SIZE_INVALID")
            headers = {
                "Authorization": f"Bearer {self._credential}",
                "Content-Type": content_type,
                "Content-Length": str(metadata.st_size),
                "X-Kujo-Filename": filename,
                "Idempotency-Key": idempotency_key,
            }
            with os.fdopen(descriptor, "rb", closefd=False) as body:
                status, response_body = self._file_transport(self._base_url + "/v1/blobs", "PUT", headers, body, metadata.st_size)
            return self._decode_response(status, response_body)
        finally:
            os.close(descriptor)

    def send(self, message: Message, idempotency_key: str) -> Dict[str, Any]:
        if not idempotency_key or len(idempotency_key) > 200 or "\r" in idempotency_key or "\n" in idempotency_key:
            raise KujoEmailError("EMAIL_SDK_IDEMPOTENCY_KEY_INVALID")
        return self._call("/v1/messages", "POST", message.payload(), {"Idempotency-Key": idempotency_key})

    def trace(self, message_id: str) -> Dict[str, Any]:
        if not isinstance(message_id, str) or len(message_id) > 128 or re.fullmatch(r"em_msg_[A-Za-z0-9_-]+", message_id) is None:
            raise KujoEmailError("EMAIL_SDK_MESSAGE_ID_INVALID")
        return self._call(f"/v1/messages/{message_id}/trace", "GET")
