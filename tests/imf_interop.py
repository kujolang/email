#!/usr/bin/env python3
"""Independent Python standard-library oracle for bounded IMF semantics."""

import email.header
import email.utils
import json
import os
import pathlib
import subprocess
import tempfile

import jsonschema


REPO = pathlib.Path(__file__).resolve().parent.parent
KUJO = os.environ.get("KUJO_BIN", str(REPO.parent / "kujo" / "target" / "debug" / "kujo"))
IMF_SCHEMA = json.loads((REPO / "schemas" / "imf.schema.json").read_text())


def kujo_parse(action: str, value: str) -> dict:
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8") as fixture:
        fixture.write(value)
        fixture.flush()
        completed = subprocess.run(
            [KUJO, "run", str(REPO / "tests" / "imf_parse_fixture.kujo"), "--", action, fixture.name],
            cwd=REPO,
            check=True,
            capture_output=True,
            text=True,
        )
    return json.loads(completed.stdout)


def decode_header(value: str) -> str:
    parts = email.header.decode_header(value)
    return "".join(part.decode(charset or "ascii") if isinstance(part, bytes) else part for part, charset in parts)


def main() -> None:
    checks = 0
    for encoded in (
        "=?UTF-8?B?Sm9zw6kgQW5kcsOp?=",
        "Status: =?UTF-8?Q?caf=C3=A9?= ready",
        "=?US-ASCII?Q?Keith_Moore?=  =?UTF-8?B?Sm9zw6k=?=",
        "=?ISO-8859-1?Q?caf=E9?=",
        "=?windows-1252?Q?smart_=91quotes=92?=",
    ):
        actual = kujo_parse("unstructured", encoded)
        assert actual["ok"] and actual["value"] == decode_header(encoded)
        checks += 1
        jsonschema.validate(actual, IMF_SCHEMA)
        checks += 1

    mailbox = '"Doe, John" <John.Doe+tag@Example.COM>'
    actual_mailbox = kujo_parse("mailbox", mailbox)
    jsonschema.validate(actual_mailbox, IMF_SCHEMA)
    expected_name, expected_address = email.utils.parseaddr(mailbox)
    assert actual_mailbox["ok"] and actual_mailbox["display_name"].strip('"') == expected_name
    checks += 1
    assert actual_mailbox["address"].lower() == expected_address.lower()
    checks += 1

    date = "Fri, 21 Nov 1997 09:55:06 -0600"
    actual_date = kujo_parse("date", date)
    jsonschema.validate(actual_date, IMF_SCHEMA)
    expected_date = email.utils.parsedate_to_datetime(date)
    assert actual_date["ok"] and (actual_date["year"], actual_date["month"], actual_date["day"]) == (expected_date.year, expected_date.month, expected_date.day)
    checks += 1
    assert actual_date["zone_offset_minutes"] == int(expected_date.utcoffset().total_seconds() // 60)
    checks += 1

    print(f"IMF interoperability tests: {checks} passed")


if __name__ == "__main__":
    main()
