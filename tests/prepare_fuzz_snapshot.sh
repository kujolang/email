#!/usr/bin/env bash
# Run only against a disposable Kujo 1.11.0 archive. Cargo treats fuzz/ as a
# separate workspace, so it misses the runtime's path patches for search.
set -euo pipefail
root="${1:?expected a disposable Kujo 1.11.0 source directory}"
test ! -e "$root/.git" || { echo "Use a git archive, not a checkout" >&2; exit 1; }
grep -Fxq 'version = "1.11.0"' "$root/Cargo.toml"
test -f "$root/fuzz/Cargo.toml"
for dep in globset-0.4.22 ignore-0.4.35 walkdir-2.5.0; do
  test -f "$root/vendor/$dep/Cargo.toml"
done
mkdir -p "$root/.cargo"
# Never overwrite operator configuration.
set -C
cat >"$root/.cargo/config.toml" <<'TOML'
[patch.crates-io]
globset = { path = "vendor/globset-0.4.22" }
ignore = { path = "vendor/ignore-0.4.35" }
walkdir = { path = "vendor/walkdir-2.5.0" }
TOML
