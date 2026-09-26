#!/bin/sh
# Observe the actual module at filesystem boundaries; no sleeps or product hooks.
set -eu
cd "$(dirname "$0")/.."
umask 022
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
KUJO_BIN="${KUJO_BIN:-kujo}"
# A restrictive caller umask must not hide create-before-chmod publication.
sed -e 's/io_set_permissions(/observe_permissions(/g' \
    -e 's/publish_directory_noreplace(/competing_publish(/g' \
    src/blob_store.kujo > "$fixture/observed.kujo"
cat tests/blob_directory_publication_cases.kujo >> "$fixture/observed.kujo"
for engine in vm interpreter; do
    for scenario in normal winner unsafe; do
        root="$fixture/$engine-$scenario"
        mkdir -m 700 "$root" "$root/objects"
        set -- --untrusted --allow-fs-read --allow-fs-write --allow-fs-delete --allow-env-read
        if [ "$engine" = interpreter ]; then set -- "$@" --interpreter; fi
        CAS_FIXTURE="$root" CAS_SCENARIO="$scenario" "$KUJO_BIN" run "$@" "$fixture/observed.kujo"
        test -z "$(find "$root/objects" -name '.tenant-*' -print)"
    done
done
printf 'CAS directory publication: six VM/interpreter boundary checks passed\n'
