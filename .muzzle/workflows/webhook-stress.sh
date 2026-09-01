#!/usr/bin/env bash
set -euo pipefail

export KUJO_BIN=/Users/robertdevore/2026/Kujolang/kujo-repos/kujo/target/release/kujo
iterations="${WEBHOOK_STRESS_ITERATIONS:-10}"

for iteration in $(seq 1 "${iterations}"); do
  echo "webhook integration iteration ${iteration}/${iterations}"
  bash tests/webhook_integration.sh
done
