#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
handoff="${repo_dir}/agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
todo="${repo_dir}/agent/TODO.md"

test -f "${handoff}"
test "$(grep -Ec '^### Gate [0-9]+ — ' "${handoff}")" -eq 10
external_open="$(awk '/^## Remaining production-certification gates$/ { inside=1; next } /^## / { inside=0 } inside && /^- \[ \] / { count++ } END { print count+0 }' "${todo}")"
test "${external_open}" -eq 10

grep -Fq 'NOT READY FOR INTERNET EXPOSURE OR PRODUCTION SEND' "${handoff}"
grep -Fq 'Operator input sheet' "${handoff}"
grep -Fq 'Global safety rules' "${handoff}"
grep -Fq 'Final readiness and repository closeout' "${handoff}"
grep -Fq 'Copyable next-agent kickoff' "${handoff}"
grep -Fq 'KUJO_EMAIL_ALLOW_DNS_FIXTURE' "${handoff}"
grep -Fq 'KUJO_EMAIL_ALLOW_PROVIDER_FIXTURE' "${handoff}"
grep -Fq 'KUJO_EMAIL_ALLOW_S3_FIXTURE' "${handoff}"

references=(
  agent/TODO.md
  agent/HANDOFF.md
  docs/PRODUCTION_READINESS.md
  docs/OPERATIONS.md
  docs/DNS.md
  docs/SECURITY.md
  docs/PERFORMANCE_PLAN.md
  docs/PROVIDER_FEEDBACK_2026-09-04.md
  docs/TRACEABILITY.md
  evidence/INDEX.md
  .loop-engineering/loop.yml
)

for reference in "${references[@]}"; do
  test -f "${repo_dir}/${reference}"
  grep -Fq "${reference}" "${handoff}"
done

echo "production certification handoff contract passed"
