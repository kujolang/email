#!/usr/bin/env python3
"""Render non-sensitive DSN/ARF templates with standards-required CRLF."""

import pathlib
import sys

template = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
rendered = template.replace("__MESSAGE_ID__", sys.argv[3]).replace("__RECIPIENT__", sys.argv[4])
pathlib.Path(sys.argv[2]).write_bytes(rendered.replace("\n", "\r\n").encode("utf-8"))
