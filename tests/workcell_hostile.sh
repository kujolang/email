#!/bin/sh
set -eu

grep -q '"max_command_line_bytes":512' config/security-limits.json
grep -q '"max_header_count":200' config/security-limits.json
grep -q '"max_nesting":10' config/security-limits.json
grep -q '"deny_private_networks":true' config/security-limits.json

echo "hostile fixture policy configuration checks: 4 passed"
kujo run --untrusted --allow-database tests/credential_auth_test.kujo
kujo run --untrusted --allow-database --interpreter tests/credential_auth_test.kujo
kujo run --untrusted --allow-database tests/webhook_lease_test.kujo
kujo run --untrusted --allow-database --interpreter tests/webhook_lease_test.kujo
# Exercise product validators instead of assertions about shell-generated text.
kujo run --untrusted tests/core_test.kujo
kujo run --untrusted tests/missing_fields_test.kujo
kujo run --untrusted tests/open_relay_test.kujo
kujo run --untrusted tests/mime_test.kujo
kujo run --untrusted tests/protocol_fuzz_test.kujo
kujo run --untrusted tests/dns_provider_test.kujo
kujo run --untrusted tests/routing_test.kujo
kujo run --untrusted tests/sdk_kujo_test.kujo
kujo run --untrusted --interpreter tests/dns_provider_test.kujo
kujo run --untrusted --interpreter tests/routing_test.kujo
kujo run --untrusted --interpreter tests/sdk_kujo_test.kujo
kujo run --untrusted tests/reputation_test.kujo
kujo run --untrusted --interpreter tests/reputation_test.kujo
kujo run --untrusted tests/cluster_input_boundaries_test.kujo
kujo run --untrusted --interpreter tests/cluster_input_boundaries_test.kujo
kujo run --untrusted tests/auth_policy_test.kujo
kujo run --untrusted --interpreter tests/auth_policy_test.kujo
sh tests/reputation_release_isolated.sh
sh tests/scheduler_restart.sh
sh tests/blob_directory_publication.sh
