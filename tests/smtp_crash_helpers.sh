#!/usr/bin/env bash
# Shared by crash fixtures that own fixture_pid and worker_pid.
wait_for_connection() {
  # The SMTP fixture's existing accept deadline bounds VM startup.
  # A separate protocol-boundary deadline starts only after TCP connects.
  while [[ ! -s "$1" ]]; do
    if ! kill -0 "${fixture_pid}" 2>/dev/null || ! kill -0 "${worker_pid}" 2>/dev/null; then
      echo "crash worker or fixture exited before connection" >&2
      cat "$2.out" "$2.err" >&2
      return 1
    fi
    sleep 0.05
  done
}
