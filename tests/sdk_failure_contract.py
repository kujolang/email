"""Malformed upstream responses and hostile local paths stay inside SDK errors."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import traceback
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "sdk/python"))
from kujo_email import Client, KujoEmailError


def denied(action, code):
    try:
        action()
    except KujoEmailError as failure:
        assert failure.code == code, (failure.code, code)
        assert str(failure) == code
        assert len(str(failure).encode()) <= 128
    else:
        raise AssertionError("invalid input accepted")


cases = 0
valid_json = b'{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{"value":"ok"}}'
for encoding in ("utf-16", "utf-32"):
    denied(lambda: Client._decode_response(200, valid_json.decode().encode(encoding)), "EMAIL_SDK_RESPONSE_INVALID")
for constant in ("NaN", "Infinity", "-Infinity"):
    raw_constant = b'{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{"value":' + constant.encode() + b'}}'
    denied(lambda: Client._decode_response(200, raw_constant), "EMAIL_SDK_RESPONSE_INVALID")
assert Client._decode_response(200, valid_json)["ok"] is True
assert Client._decode_response(200, b"\xef\xbb\xbf" + valid_json)["ok"] is True
assert Client._decode_response(200, valid_json.replace(b'"value":"ok"', b'"value":"NaN"'))["data"]["value"] == "NaN"
credential_cases = 0
credential_marker = "synthetic-credential-marker"
for credential in (None, 123, [], "", " ", credential_marker + "\r\nInjected: yes",
                   credential_marker + "\t", credential_marker + "\x00",
                   credential_marker + "\x7f", credential_marker + "é", credential_marker + "🙂"):
    with patch("socket.create_connection") as connect:
        try:
            Client("http://127.0.0.1:1", credential).trace("em_msg_fixture")
        except KujoEmailError as failure:
            assert failure.code == "EMAIL_SDK_CLIENT_INVALID"
            assert str(failure) == failure.code
            assert credential_marker not in "".join(traceback.format_exception(type(failure), failure, failure.__traceback__))
        else:
            raise AssertionError("unsafe credential accepted")
        connect.assert_not_called()
    credential_cases += 1
for base in (None, 123, []):
    denied(lambda: Client(base, "fixture"), "EMAIL_SDK_CLIENT_INVALID")

for ok in (None, 0, 1, "false", [], {}):
    body = json.dumps({"schema": "dev.kujolang.email.api.v1", "ok": ok}).encode()
    denied(lambda: Client._decode_response(200, body), "EMAIL_SDK_RESPONSE_SCHEMA_INVALID")
    cases += 1
for data in (None, [], 1, "text", {"result": None}, {"result": []},
             {"result": {"code": {"private": "fixture"}}},
             {"result": {"code": "BAD\nCONTROL"}}, {"result": {"code": "X" * 129}}):
    body = json.dumps({"schema": "dev.kujolang.email.api.v1", "ok": False, "data": data}).encode()
    denied(lambda: Client._decode_response(400, body), "EMAIL_SDK_REQUEST_FAILED")
    cases += 1
body = b'{"schema":"dev.kujolang.email.api.v1","ok":false,"data":{"result":{"code":"EMAIL_AUTH_INVALID"}}}'
denied(lambda: Client._decode_response(401, body), "EMAIL_AUTH_INVALID")
denied(lambda: Client._decode_response(200, b"[]"), "EMAIL_SDK_RESPONSE_SCHEMA_INVALID")
# C JSON decoders have different nesting limits across supported Python versions.
# Trigger the parser failure itself so this proves the SDK translates it,
# independently of whether a particular nesting depth reaches that limit.
with patch("kujo_email.json.loads", side_effect=RecursionError("fixture nesting limit")):
    denied(lambda: Client._decode_response(200, b"[]"), "EMAIL_SDK_RESPONSE_INVALID")

calls = []
client = Client("https://example.test", "fixture", transport=lambda *args: calls.append(args))
for identity in ("em_msg_", "em_msg_x/../../queue/status?ignored=", "em_msg_x%2ftrace", "em_msg_x#fragment",
                 "em_msg_x\n", "em_msg_" + "x" * 122, None):
    denied(lambda: client.trace(identity), "EMAIL_SDK_MESSAGE_ID_INVALID")
assert calls == []

with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    regular = root / "regular"
    regular.write_bytes(b"fixture")
    link = root / "link"
    link.symlink_to(regular)
    denied(lambda: client.upload_blob(str(root), "f", "text/plain", "fixture"), "EMAIL_SDK_BLOB_FILE_INVALID")
    if hasattr(os, "O_NOFOLLOW"):
        denied(lambda: client.upload_blob(str(link), "f", "text/plain", "fixture"), "EMAIL_SDK_BLOB_FILE_INVALID")
    if hasattr(os, "mkfifo"):
        fifo = root / "fifo"
        os.mkfifo(fifo)
        # A separate process makes a regression bounded without supplying a writer.
        program = "from kujo_email import Client,KujoEmailError\ntry:\n Client('https://example.test','fixture').upload_blob(__import__('sys').argv[1],'f','text/plain','fixture')\nexcept KujoEmailError as e:\n assert e.code=='EMAIL_SDK_BLOB_FILE_INVALID'\nelse:\n raise AssertionError('FIFO accepted')"
        subprocess.run([sys.executable, "-c", program, str(fifo)],
                       env={**os.environ, "PYTHONPATH": str(ROOT / "sdk/python")},
                       check=True, timeout=5, capture_output=True)
print(json.dumps({"passed": True, "malformed_envelopes": cases, "trace_transport_calls": len(calls),
                  "credential_negatives": credential_cases, "credential_tracebacks_secret_free": True,
                  "fifo_rejected_before_transport": hasattr(os, "mkfifo"), "error_bytes_max": 128}))
