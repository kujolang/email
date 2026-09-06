"""Independent OpenSSL signatures exercise RFC 6376 absent-header semantics."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
KUJO = os.environ["KUJO_BIN"]

with tempfile.TemporaryDirectory() as directory:
    directory = Path(directory)
    key = directory / "key.pem"
    subprocess.run(["openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt",
                    "rsa_keygen_bits:2048", "-out", str(key)], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    public = subprocess.check_output(["openssl", "pkey", "-in", str(key),
                                      "-pubout", "-outform", "DER"])
    body_hash = base64.b64encode(hashlib.sha256(b"body\r\n").digest()).decode()
    body_path = directory / "body.txt"
    body_path.write_bytes(b"body\r\n")
    def check_headers(headers, expected):
        fixture = {"headers": headers, "body_path": str(body_path),
                   "dns": {"k1._domainkey.example.com": {"TXT": [
                       "v=DKIM1; k=rsa; p=" + base64.b64encode(public).decode()]}}}
        path = directory / "fixture.json"
        path.write_text(json.dumps(fixture))
        for mode in ([], ["--interpreter"]):
            result = json.loads(subprocess.check_output(
                [KUJO, "run", *mode, "tests/dkim_oversigning_fixture.kujo"], cwd=ROOT,
                env={**os.environ, "KUJO_EMAIL_DKIM_OVERSIGN_FIXTURE": str(path)}, timeout=60))
            assert result["code"] == expected, (expected, mode, result)

    for include_signature in (False, True):
        names = "from:subject:subject:x-absent" + (":dkim-signature" if include_signature else "")
        unsigned = ("v=1; a=rsa-sha256; c=relaxed/relaxed; d=example.com; s=k1; "
                    f"h={names}; bh={body_hash}; b=")
        signed_input = b"from:sender@example.com\r\nsubject:original\r\n"
        if include_signature:
            signed_input += b"dkim-signature:older-signature\r\n"
        signed_input += ("dkim-signature:" + unsigned).encode()
        signature = subprocess.check_output(["openssl", "dgst", "-sha256", "-sign", str(key)], input=signed_input)
        headers = [{"name": "dkim-signature", "value": unsigned + base64.b64encode(signature).decode()},
                   {"name": "from", "value": "sender@example.com"},
                   {"name": "subject", "value": "original"}]
        if include_signature:
            headers.append({"name": "dkim-signature", "value": "older-signature"})
        # Oversigning must accept absence, then detect insertion of either field.
        for inserted in (None, "subject", "x-absent"):
            variant = headers + ([{"name": inserted, "value": "injected"}] if inserted else [])
            check_headers(variant, "DKIM_SIGNATURE_MISMATCH" if inserted else "DKIM_PASS")
        # Even a cryptographically matching signature cannot replace a missing
        # mandatory From field in a caller-supplied parsed-message object.
        missing_from_input = signed_input.removeprefix(b"from:sender@example.com\r\n")
        missing_from_signature = subprocess.check_output(
            ["openssl", "dgst", "-sha256", "-sign", str(key)], input=missing_from_input)
        missing_from_headers = [dict(h) for h in headers if h["name"] != "from"]
        missing_from_headers[0]["value"] = unsigned + base64.b64encode(missing_from_signature).decode()
        check_headers(missing_from_headers, "DKIM_SIGNED_HEADER_MISSING")
print("DKIM oversigning independent OpenSSL cases: 16 passed")
