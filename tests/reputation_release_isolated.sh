#!/bin/sh
set -eu
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
# Reuse the production declarations and the same storage regressions as the
# host suite. This needs only filesystem, database and environment capabilities.
awk '$0 == "let argv := args()" { count++ } END { exit count != 1 }' src/main.kujo
awk '$0 == "let argv := args()" { exit } { print }' src/main.kujo > "$fixture/release.kujo"
cat tests/reputation_release_cases.kujo >> "$fixture/release.kujo"
KUJO_EMAIL_STATE_DIR="$fixture/vm" kujo run --untrusted --allow-fs-read --allow-fs-write --allow-database --allow-env-read "$fixture/release.kujo" > "$fixture/vm.out"
KUJO_EMAIL_STATE_DIR="$fixture/interpreter" kujo run --untrusted --allow-fs-read --allow-fs-write --allow-database --allow-env-read --interpreter "$fixture/release.kujo" > "$fixture/interpreter.out"
cmp "$fixture/vm.out" "$fixture/interpreter.out"
printf 'Isolated reputation release: both engines passed with identical output\n'
