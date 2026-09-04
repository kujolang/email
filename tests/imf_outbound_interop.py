#!/usr/bin/env python3
"""Independent Python oracle for Kujo's outbound IMF encoding and folding."""

import email.header
import json
import os
import pathlib
import subprocess
import tempfile
from email import policy
from email.parser import BytesParser


REPO = pathlib.Path(__file__).resolve().parent.parent
KUJO = os.environ.get("KUJO_BIN", str(REPO.parent / "kujo" / "target" / "debug" / "kujo"))


def decode(value: str) -> str:
    return "".join(
        part.decode(charset or "ascii") if isinstance(part, bytes) else part
        for part, charset in email.header.decode_header(value)
    )


def main() -> None:
    subject = "café déjà vu — receipt " * 20
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8") as fixture:
        fixture.write(subject)
        fixture.flush()
        completed = subprocess.run(
            [KUJO, "run", str(REPO / "tests" / "imf_outbound_fixture.kujo"), "--", fixture.name],
            cwd=REPO,
            check=True,
            capture_output=True,
            text=True,
        )
    result = json.loads(completed.stdout)
    assert result["ok"], result
    wire = result["wire"].encode("utf-8")
    header_block = wire.split(b"\r\n\r\n", 1)[0]
    physical_lines = header_block.split(b"\r\n")
    assert all(len(line) <= 998 for line in physical_lines)
    subject_lines = [line for line in physical_lines if line.startswith(b"Subject:") or line.startswith(b" ")]
    assert subject_lines and all(len(line) <= 76 for line in subject_lines)
    parsed = BytesParser(policy=policy.default).parsebytes(wire)
    decoded_subject = decode(str(parsed["Subject"]))
    assert decoded_subject == subject, (repr(decoded_subject), repr(subject))
    assert parsed["From"].addresses[0].username == "Sender"
    assert parsed["From"].addresses[0].domain == "example.com"
    print("outbound IMF interoperability tests: 5 passed")


if __name__ == "__main__":
    main()
