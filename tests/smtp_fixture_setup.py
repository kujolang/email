"""Separate bounded fixture configuration from the SMTP accept deadline."""

import os
import tempfile
import time
from pathlib import Path


def wait_for_setup(ready_file, timeout_seconds):
    if timeout_seconds < 1 or timeout_seconds > 300:
        raise RuntimeError("setup timeout must be between 1 and 300 seconds")
    if ready_file:
        deadline = time.monotonic() + timeout_seconds
        while not Path(ready_file).is_file():
            if time.monotonic() >= deadline:
                raise TimeoutError("fixture setup did not become ready")
            time.sleep(0.02)


def publish_port(port_file, port):
    """Make the readiness path visible only after its complete port is written."""
    destination = Path(port_file)
    fd, name = tempfile.mkstemp(prefix=destination.name + ".", dir=destination.parent)
    os.close(fd)
    staging = Path(name)
    try:
        staging.write_text(str(port), encoding="ascii")
        staging.replace(destination)
    finally:
        staging.unlink(missing_ok=True)
