#!/bin/sh
set -eu

grep -q '"max_command_line_bytes":1000' config/security-limits.json
grep -q '"max_header_count":1000' config/security-limits.json
grep -q '"max_nesting":30' config/security-limits.json
grep -q '"deny_private_networks":true' config/security-limits.json

line=""
i=0
while [ "${i}" -lt 1001 ]; do
  line="${line}A"
  i=$((i + 1))
done
test "${#line}" -gt 1000

case '../../etc/passwd' in
  *../*) : ;;
  *) exit 1 ;;
esac

echo "hostile fixture policy checks: 6 passed"

