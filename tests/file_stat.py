"""Portable fixture metadata; preserve exact mode/size checks on macOS/Linux."""
import os
import stat
import sys

if len(sys.argv) != 3 or sys.argv[1] not in ("mode", "size"):
    raise SystemExit("usage: file_stat.py mode|size PATH")
metadata = os.lstat(sys.argv[2])
print(format(stat.S_IMODE(metadata.st_mode), "o") if sys.argv[1] == "mode" else metadata.st_size)
