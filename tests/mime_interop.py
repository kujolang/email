#!/usr/bin/env python3
"""Independent Python stdlib interoperability oracle for bounded MIME metadata."""

import json
import os
import pathlib
import subprocess
import tempfile
from email import policy
from email.parser import BytesParser

import jsonschema


REPO = pathlib.Path(__file__).resolve().parent.parent
KUJO = os.environ.get("KUJO_BIN", str(REPO.parent / "kujo" / "target" / "debug" / "kujo"))
MIME_SCHEMA = json.loads((REPO / "schemas" / "mime-message.schema.json").read_text())


def kujo_parse(raw: bytes) -> dict:
    with tempfile.NamedTemporaryFile(suffix=".eml") as fixture:
        fixture.write(raw)
        fixture.flush()
        completed = subprocess.run(
            [KUJO, "run", str(REPO / "tests" / "mime_parse_fixture.kujo"), "--", fixture.name],
            cwd=REPO,
            check=True,
            capture_output=True,
            text=True,
        )
    return json.loads(completed.stdout)


def reference(raw: bytes) -> tuple[str, int, int]:
    message = BytesParser(policy=policy.default).parsebytes(raw)
    walked = list(message.walk())
    attachments = sum(1 for part in walked if part.get_content_disposition() == "attachment" or part.get_filename())
    return message.get_content_type(), len(walked), attachments


def main() -> None:
    root = b"Date: Fri, 21 Nov 1997 09:55:06 -0600\r\nFrom: sender@example.net\r\n"
    fixtures = [
        (
            root + b"To: inbox@example.com\r\nContent-Type: text/plain; charset=utf-8\r\n\r\nhello",
            "plain",
        ),
        (
            root + b"Content-Type: multipart/alternative; boundary=alt\r\n\r\n"
            b"--alt\r\nContent-Type: text/plain\r\n\r\nplain\r\n"
            b"--alt\r\nContent-Type: text/html\r\n\r\n<p>html</p>\r\n--alt--",
            "alternative",
        ),
        (
            root + b"Content-Type: multipart/mixed; boundary=mix\r\n\r\n"
            b"--mix\r\nContent-Type: text/plain\r\n\r\nbody\r\n"
            b"--mix\r\nContent-Type: application/octet-stream\r\n"
            b"Content-Disposition: attachment; filename=report.txt\r\n"
            b"Content-Transfer-Encoding: base64\r\n\r\nSGVsbG8=\r\n--mix--",
            "attachment",
        ),
    ]
    checks = 0
    for raw, label in fixtures:
        expected_type, expected_parts, expected_attachments = reference(raw)
        actual = kujo_parse(raw)
        assert actual["ok"], label
        checks += 1
        jsonschema.validate(actual, MIME_SCHEMA)
        checks += 1
        assert actual["media_type"] == expected_type, label
        checks += 1
        assert actual["part_count"] == expected_parts, label
        checks += 1
        assert actual["attachment_count"] == expected_attachments, label
        checks += 1
        assert actual["body_included"] is False and "body" not in actual, label
        checks += 1

    unsafe = kujo_parse(
        b"Content-Type: application/octet-stream\r\n"
        b"Content-Disposition: attachment; filename=../secret.txt\r\n\r\nbody"
    )
    assert unsafe["ok"] is False and unsafe["code"] == "MIME_FILENAME_UNSAFE"
    checks += 1

    extended_raw = (
        root
        + b"Content-Type: multipart/mixed; boundary=ext\r\n\r\n"
        b"--ext\r\nContent-Type: text/plain\r\n\r\nbody\r\n"
        b"--ext\r\nContent-Type: application/pdf\r\n"
        b"Content-Disposition: attachment; filename*1*=report%2Epdf; "
        b"filename*0*=utf-8'en'quarterly%20\r\n\r\n%PDF\r\n--ext--"
    )
    reference_message = BytesParser(policy=policy.default).parsebytes(extended_raw)
    reference_filename = list(reference_message.walk())[2].get_filename()
    actual_extended = kujo_parse(extended_raw)
    assert actual_extended["ok"]
    checks += 1
    jsonschema.validate(actual_extended, MIME_SCHEMA)
    checks += 1
    assert reference_filename == "quarterly report.pdf"
    checks += 1
    assert actual_extended["parts"][1]["filename"] == reference_filename
    checks += 1
    assert actual_extended["parts"][1]["filename_charset"] == "utf-8"
    assert actual_extended["parts"][1]["filename_language"] == "en"
    assert actual_extended["parts"][1]["filename_extended"] is True
    assert actual_extended["parts"][1]["filename_segment_count"] == 2
    checks += 1
    assert actual_extended["attachment_count"] == 1
    checks += 1
    print(f"mime interoperability tests: {checks} passed")


if __name__ == "__main__":
    main()
