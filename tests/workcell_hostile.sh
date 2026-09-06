#!/bin/sh
set -eu

grep -q '"max_command_line_bytes":512' config/security-limits.json
grep -q '"max_header_count":200' config/security-limits.json
grep -q '"max_nesting":10' config/security-limits.json
grep -q '"deny_private_networks":true' config/security-limits.json

echo "hostile fixture policy configuration checks: 4 passed"
# Exercise product validators instead of assertions about shell-generated text.
kujo run --untrusted tests/core_test.kujo
kujo run --untrusted tests/missing_fields_test.kujo
kujo run --untrusted tests/open_relay_test.kujo
kujo run --untrusted tests/mime_test.kujo
kujo run --untrusted tests/protocol_fuzz_test.kujo
