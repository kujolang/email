#!/usr/bin/env python3
import hashlib
import hmac
import http.server
import json
import os
import pathlib
import sys
import datetime
import urllib.parse
import xml.etree.ElementTree as ET

ACCESS_KEY = "AKIDEXAMPLE"
SECRET_KEY = "wJalrXUtnFEMI_K7MDENG_bPxRfiCYEXAMPLEKEY"


def sign(key: bytes, value: str) -> bytes:
    return hmac.new(key, value.encode(), hashlib.sha256).digest()


class S3Fixture(http.server.BaseHTTPRequestHandler):
    server_version = "KujoS3Fixture/1"

    def log_message(self, _format, *_args):
        return

    def reject(self, status: int):
        self.send_response(status)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def object_path(self):
        parsed = urllib.parse.urlsplit(self.path)
        parts = pathlib.PurePosixPath(urllib.parse.unquote(parsed.path)).parts
        if len(parts) < 4 or parts[0] != "/" or parts[1] != "kujo-email-fixture":
            return None
        relative = pathlib.PurePosixPath(*parts[2:])
        if ".." in relative.parts:
            return None
        return self.server.root.joinpath(*relative.parts)

    def authorized(self, body_hash: str) -> bool:
        authorization = self.headers.get("Authorization", "")
        if not authorization.startswith("AWS4-HMAC-SHA256 "):
            return False
        fields = {}
        for item in authorization.removeprefix("AWS4-HMAC-SHA256 ").split(", "):
            key, sep, value = item.partition("=")
            if not sep:
                return False
            fields[key] = value
        credential = fields.get("Credential", "").split("/")
        if len(credential) != 5 or credential[0] != ACCESS_KEY or credential[3:] != ["s3", "aws4_request"]:
            return False
        amz_date = self.headers.get("X-Amz-Date", "")
        payload_header = self.headers.get("X-Amz-Content-Sha256", "")
        if len(amz_date) != 16 or payload_header != body_hash or credential[1] != amz_date[:8]:
            return False
        signed_headers = fields.get("SignedHeaders", "")
        names = signed_headers.split(";")
        if names != sorted(names) or names != ["host", "x-amz-content-sha256", "x-amz-date"]:
            return False
        parsed = urllib.parse.urlsplit(self.path)
        canonical_headers = "".join(f"{name}:{self.headers.get(name, '').strip()}\n" for name in names)
        canonical_request = "\n".join([
            self.command,
            parsed.path,
            parsed.query,
            canonical_headers,
            signed_headers,
            body_hash,
        ])
        scope = "/".join(credential[1:])
        string_to_sign = "\n".join([
            "AWS4-HMAC-SHA256",
            amz_date,
            scope,
            hashlib.sha256(canonical_request.encode()).hexdigest(),
        ])
        key = sign(("AWS4" + SECRET_KEY).encode(), credential[1])
        key = sign(key, credential[2])
        key = sign(key, "s3")
        key = sign(key, "aws4_request")
        expected = hmac.new(key, string_to_sign.encode(), hashlib.sha256).hexdigest()
        return hmac.compare_digest(expected, fields.get("Signature", ""))

    def do_PUT(self):
        try:
            length = int(self.headers.get("Content-Length", "-1"))
        except ValueError:
            return self.reject(400)
        if length < 1 or length > 26_214_400:
            return self.reject(413)
        body = self.rfile.read(length)
        digest = hashlib.sha256(body).hexdigest()
        target = self.object_path()
        if target is None or not self.authorized(digest):
            return self.reject(403)
        target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        if target.exists() and target.read_bytes() != body:
            return self.reject(409)
        target.write_bytes(body)
        os.chmod(target, 0o600)
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlsplit(self.path)
        query = urllib.parse.parse_qs(parsed.query, strict_parsing=True) if parsed.query else {}
        if parsed.path == "/kujo-email-fixture" and query.get("list-type") == ["2"]:
            empty_hash = hashlib.sha256(b"").hexdigest()
            if not self.authorized(empty_hash):
                return self.reject(403)
            prefix = query.get("prefix", [""])[0]
            try:
                max_keys = int(query.get("max-keys", ["1000"])[0])
                offset = int(query.get("continuation-token", ["0"])[0])
            except ValueError:
                return self.reject(400)
            if not prefix.startswith("kujo-email/") or max_keys < 1 or max_keys > 1000 or offset < 0:
                return self.reject(400)
            bucket_root = self.server.root / "kujo-email"
            entries = []
            if bucket_root.exists():
                for path in sorted(item for item in bucket_root.rglob("*.blob") if item.is_file()):
                    key = path.relative_to(self.server.root).as_posix()
                    if key.startswith(prefix):
                        entries.append((key, path))
            root = ET.Element("ListBucketResult")
            selected = entries[offset:offset + max_keys]
            truncated = offset + len(selected) < len(entries)
            ET.SubElement(root, "IsTruncated").text = "true" if truncated else "false"
            if truncated:
                ET.SubElement(root, "NextContinuationToken").text = str(offset + len(selected))
            for key, path in selected:
                content = ET.SubElement(root, "Contents")
                ET.SubElement(content, "Key").text = key
                observed = datetime.datetime.fromtimestamp(path.stat().st_mtime, datetime.timezone.utc)
                ET.SubElement(content, "LastModified").text = observed.strftime("%Y-%m-%dT%H:%M:%S.000Z")
                ET.SubElement(content, "Size").text = str(path.stat().st_size)
            body = ET.tostring(root, encoding="utf-8", xml_declaration=True)
            self.send_response(200)
            self.send_header("Content-Type", "application/xml")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        target = self.object_path()
        empty_hash = hashlib.sha256(b"").hexdigest()
        if target is None or not self.authorized(empty_hash):
            return self.reject(403)
        if not target.is_file():
            return self.reject(404)
        body = target.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_DELETE(self):
        target = self.object_path()
        empty_hash = hashlib.sha256(b"").hexdigest()
        if target is None or not self.authorized(empty_hash):
            return self.reject(403)
        if target.exists():
            target.unlink()
        self.send_response(204)
        self.send_header("Content-Length", "0")
        self.end_headers()


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: s3_fixture_server.py ROOT PORT_FILE")
    root = pathlib.Path(sys.argv[1]).resolve()
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), S3Fixture)
    server.root = root
    pathlib.Path(sys.argv[2]).write_text(json.dumps({"port": server.server_port}))
    server.serve_forever()


if __name__ == "__main__":
    main()
