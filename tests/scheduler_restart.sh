#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
fixture="$(mktemp -d)"
cleanup() {
    status=$?
    if [ "$status" -eq 0 ]; then rm -rf "$fixture"; else printf 'Scheduler restart fixture retained: %s\n' "$fixture" >&2; fi
    exit "$status"
}
trap cleanup EXIT
KUJO_BIN="${KUJO_BIN:-kujo}"
export KUJO_BIN
awk '$0 == "let argv := args()" { count++ } END { exit count != 1 }' src/main.kujo
awk '$0 == "let argv := args()" { exit } { print }' src/main.kujo > "$fixture/restart.kujo"
cat tests/scheduler_restart_cases.kujo >> "$fixture/restart.kujo"
for engine in vm interpreter; do
    set -- --untrusted --allow-fs-read --allow-fs-write --allow-database --allow-env-read --allow-clock --allow-process-exec
    if [ "$engine" = interpreter ]; then set -- "$@" --interpreter; fi
    KUJO_EMAIL_STATE_DIR="$fixture/$engine" "$KUJO_BIN" run "$@" "$fixture/restart.kujo" > "$fixture/$engine.out"
done
cmp "$fixture/vm.out" "$fixture/interpreter.out"
printf 'Scheduler restart accounting: VM/interpreter output identical\n'
