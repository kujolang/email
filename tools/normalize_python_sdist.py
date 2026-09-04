#!/usr/bin/env python3
"""Rewrite a Python sdist as a byte-reproducible, path-safe tar.gz."""

from __future__ import annotations

import gzip
import io
import os
from pathlib import Path, PurePosixPath
import sys
import tarfile


def fail(message: str) -> None:
    raise SystemExit(message)


def main() -> None:
    if len(sys.argv) != 3:
        fail("usage: normalize_python_sdist.py <input.tar.gz> <output.tar.gz>")
    source = Path(sys.argv[1])
    destination = Path(sys.argv[2])
    epoch = int(os.environ.get("SOURCE_DATE_EPOCH", "1704067200"))
    if not source.is_file() or destination.exists() or epoch < 0:
        fail("input must be a file, output must not exist, and SOURCE_DATE_EPOCH must be non-negative")

    entries: list[tuple[tarfile.TarInfo, bytes]] = []
    with tarfile.open(source, "r:gz") as archive:
        for member in archive.getmembers():
            path = PurePosixPath(member.name)
            if path.is_absolute() or ".." in path.parts or not path.parts:
                fail("sdist contains an unsafe path")
            if not (member.isfile() or member.isdir()):
                fail("sdist contains a non-file entry")
            payload = b""
            if member.isfile():
                handle = archive.extractfile(member)
                if handle is None:
                    fail("sdist file could not be read")
                payload = handle.read()
            normalized = tarfile.TarInfo(member.name.rstrip("/") + ("/" if member.isdir() else ""))
            normalized.type = tarfile.DIRTYPE if member.isdir() else tarfile.REGTYPE
            normalized.mode = 0o755 if member.isdir() or member.mode & 0o111 else 0o644
            normalized.size = len(payload)
            normalized.mtime = epoch
            normalized.uid = 0
            normalized.gid = 0
            normalized.uname = "root"
            normalized.gname = "root"
            entries.append((normalized, payload))

    tar_bytes = io.BytesIO()
    with tarfile.open(fileobj=tar_bytes, mode="w", format=tarfile.GNU_FORMAT) as archive:
        for member, payload in sorted(entries, key=lambda item: item[0].name):
            archive.addfile(member, io.BytesIO(payload) if member.isfile() else None)
    destination.parent.mkdir(parents=True, exist_ok=True)
    with destination.open("xb") as output:
        with gzip.GzipFile(filename="", mode="wb", compresslevel=9, fileobj=output, mtime=epoch) as compressed:
            compressed.write(tar_bytes.getvalue())


if __name__ == "__main__":
    main()
