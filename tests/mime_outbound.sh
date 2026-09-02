#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir="$(mktemp -d)"
trap 'rm -rf "${fixture_dir}"' EXIT
export KUJO_EMAIL_MIME_TEST_DIR="${fixture_dir}"
export KUJO_BIN="${KUJO_BIN:-/Users/robertdevore/.local/bin/kujo}"

cd "${repo_dir}"
"${KUJO_BIN}" run tests/mime_outbound_test.kujo --interpreter
rm -rf "${fixture_dir:?}"/*
"${KUJO_BIN}" run tests/mime_outbound_test.kujo
