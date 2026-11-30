KUJO ?= $(or $(shell command -v kujo),kujo)
EVAL_REPO ?= $(abspath ../eval)

.PHONY: check unit test smoke eval verify sdk-packages performance sustained-hardening systemd-live-certification cluster cluster-http cluster-control cluster-blob-lifecycle cluster-database-dr cluster-reputation cluster-service cluster-feedback cluster-tls shared-blobs s3-object-store
check:
	$(KUJO) check tests/credential_auth_test.kujo
	$(KUJO) check tests/missing_fields_test.kujo
	$(KUJO) check src/core.kujo
	$(KUJO) check src/imf.kujo
	$(KUJO) check src/smtp.kujo
	$(KUJO) check src/inbound_smtp.kujo
	$(KUJO) check src/mime.kujo
	$(KUJO) check src/feedback.kujo
	$(KUJO) check src/credential_auth.kujo
	$(KUJO) check src/tls_report.kujo
	$(KUJO) check src/mta_sts.kujo
	$(KUJO) check src/webhook.kujo
	$(KUJO) check src/webhook_service.kujo
	$(KUJO) check src/routing.kujo
	$(KUJO) check src/relay.kujo
	$(KUJO) check src/dmarc_report.kujo
	$(KUJO) check src/compressed_report.kujo
	$(KUJO) check src/open_relay.kujo
	$(KUJO) check src/auth_policy.kujo
	$(KUJO) check src/spf.kujo
	$(KUJO) check src/unsubscribe.kujo
	$(KUJO) check src/smtp_server.kujo
	$(KUJO) check src/reputation.kujo
	$(KUJO) check src/reputation_release.kujo
	$(KUJO) check src/provider_feedback.kujo
	$(KUJO) check src/dkim.kujo
	$(KUJO) check src/dkim_verify.kujo
	$(KUJO) check src/dmarc.kujo
	$(KUJO) check src/message.kujo
	$(KUJO) check src/mime_outbound.kujo
	$(KUJO) check src/artifact_lifecycle.kujo
	$(KUJO) check src/malware.kujo
	$(KUJO) check src/https_service.kujo
	$(KUJO) check src/scheduler.kujo
	$(KUJO) check src/dns_provider.kujo
	$(KUJO) check src/abuse_limits.kujo
	$(KUJO) check src/cluster.kujo
	$(KUJO) check src/cluster_reputation.kujo
	$(KUJO) check src/cluster_service.kujo
	$(KUJO) check src/cluster_service_runtime.kujo
	$(KUJO) check src/cluster_feedback.kujo
	$(KUJO) check src/control_snapshot.kujo
	$(KUJO) check src/cluster_control_runtime.kujo
	$(KUJO) check src/cluster_blob_lifecycle.kujo
	$(KUJO) check src/cluster_database_dr.kujo
	$(KUJO) check src/blob_store.kujo
	$(KUJO) check src/s3_store.kujo
	$(KUJO) check src/main.kujo
	$(KUJO) check .kujo/packs/email/commands/doctor-email.kujo
	$(KUJO) check sdk/kujo/email.kujo
	$(KUJO) check mcp/server.kujo
	$(KUJO) check tests/doctor_profile_schema_fixture.kujo
	$(KUJO) check tests/core_test.kujo
	$(KUJO) check tests/smtp_test.kujo
	$(KUJO) check tests/imf_test.kujo
	$(KUJO) check tests/imf_parse_fixture.kujo
	$(KUJO) check tests/imf_outbound_fixture.kujo
	$(KUJO) check tests/dkim_test.kujo
	$(KUJO) check tests/dkim_inbound_fixture.kujo
	$(KUJO) check tests/dkim_oversigning_fixture.kujo
	$(KUJO) check tests/dmarc_test.kujo
	$(KUJO) check tests/inbound_smtp_test.kujo
	$(KUJO) check tests/open_relay_test.kujo
	$(KUJO) check tests/mime_test.kujo
	$(KUJO) check tests/mime_file_test.kujo
	$(KUJO) check tests/mime_transfer_decode_test.kujo
	$(KUJO) check tests/mime_inspection_schema_test.kujo
	$(KUJO) check tests/mime_parse_fixture.kujo
	$(KUJO) check tests/feedback_test.kujo
	$(KUJO) check tests/auth_policy_test.kujo
	$(KUJO) check tests/spf_evaluation_test.kujo
	$(KUJO) check tests/unsubscribe_test.kujo
	$(KUJO) check tests/reputation_test.kujo
	$(KUJO) check tests/quarantine_snapshot_test.kujo
	$(KUJO) check tests/cluster_input_boundaries_test.kujo
	$(KUJO) check tests/provider_feedback_test.kujo
	$(KUJO) check tests/protocol_fuzz_test.kujo
	$(KUJO) check tests/tls_report_test.kujo
	$(KUJO) check tests/sdk_kujo_test.kujo
	$(KUJO) check tests/sdk_kujo_live.kujo
	$(KUJO) check tests/mta_sts_test.kujo
	$(KUJO) check tests/webhook_test.kujo
	$(KUJO) check tests/webhook_lease_test.kujo
	$(KUJO) check tests/webhook_service_test.kujo
	$(KUJO) check tests/routing_test.kujo
	$(KUJO) check tests/routing_acceptance_fixture.kujo
	$(KUJO) check tests/smtp_relay_fixture.kujo
	$(KUJO) check tests/relay_test.kujo
	$(KUJO) check tests/dmarc_report_test.kujo
	$(KUJO) check tests/compressed_report_test.kujo
	$(KUJO) check tests/open_relay_receipt_test.kujo
	$(KUJO) check tests/open_relay_sign_fixture.kujo
	$(KUJO) check tests/open_relay_challenge_fixture.kujo
	$(KUJO) check tests/open_relay_probe_result_test.kujo
	$(KUJO) check tests/message_test.kujo
	$(KUJO) check tests/scheduler_test.kujo
	$(KUJO) check tests/scheduler_restart_child.kujo
	$(KUJO) check tests/migration_legacy_probe.kujo
	$(KUJO) check tests/dns_provider_test.kujo
	$(KUJO) check tests/performance_primitives.kujo
	$(KUJO) check tests/cluster_init_fixture.kujo
	$(KUJO) check tests/cluster_setup_test.kujo
	$(KUJO) check tests/cluster_lease_worker.kujo
	$(KUJO) check tests/cluster_finalize_test.kujo
	$(KUJO) check tests/cluster_delivery_result_test.kujo
	$(KUJO) check tests/postgres_cluster_tls_probe.kujo
	$(KUJO) check tests/cluster_http_setup.kujo
	$(KUJO) check tests/cluster_control_runtime_test.kujo
	$(KUJO) check tests/cluster_blob_lifecycle_setup.kujo
	$(KUJO) check tests/cluster_blob_loss_fixture.kujo
	$(KUJO) check tests/cluster_reputation_setup.kujo
	$(KUJO) check tests/cluster_reputation_guard_worker.kujo
	$(KUJO) check tests/cluster_reputation_verify.kujo
	$(KUJO) check tests/cluster_reputation_projection.kujo
	$(KUJO) check tests/blob_store_unit.kujo
	$(KUJO) check tests/blob_store_put_worker.kujo
	$(KUJO) check tests/blob_store_mime_worker.kujo
	$(KUJO) check tests/s3_store_fixture.kujo
	$(KUJO) check tests/s3_inventory_fixture.kujo
	$(KUJO) check tests/mime_outbound_test.kujo
	$(KUJO) check tools/open_relay_probe.kujo

unit:
	$(KUJO) run tests/credential_auth_test.kujo
	$(KUJO) run --interpreter tests/credential_auth_test.kujo
	$(KUJO) run tests/missing_fields_test.kujo
	$(KUJO) run tests/core_test.kujo
	$(KUJO) run tests/smtp_test.kujo
	$(KUJO) run tests/imf_test.kujo
	$(KUJO) run tests/inbound_smtp_test.kujo
	$(KUJO) run tests/open_relay_test.kujo
	$(KUJO) run tests/open_relay_receipt_test.kujo
	$(KUJO) run tests/mime_test.kujo
	$(KUJO) run tests/feedback_test.kujo
	$(KUJO) run tests/auth_policy_test.kujo
	$(KUJO) run tests/dmarc_test.kujo
	$(KUJO) run tests/spf_evaluation_test.kujo
	$(KUJO) run tests/unsubscribe_test.kujo
	KUJO_BIN=$(KUJO) python3 tests/reputation_release_sqlite.py
	KUJO_BIN=$(KUJO) python3 tests/reputation_release_cli.py
	$(KUJO) run tests/reputation_test.kujo
	$(KUJO) run tests/provider_feedback_test.kujo
	$(KUJO) run tests/protocol_fuzz_test.kujo
	$(KUJO) run tests/tls_report_test.kujo
	$(KUJO) run tests/mta_sts_test.kujo
	$(KUJO) run tests/webhook_test.kujo
	$(KUJO) run tests/webhook_lease_test.kujo
	$(KUJO) run --interpreter tests/webhook_lease_test.kujo
	$(KUJO) run tests/webhook_service_test.kujo
	$(KUJO) run tests/routing_test.kujo
	$(KUJO) run tests/relay_test.kujo
	$(KUJO) run tests/dmarc_report_test.kujo
	$(KUJO) run tests/message_test.kujo
	$(KUJO) run --interpreter tests/message_test.kujo
	python3 tests/message_submit_schema.py
	$(KUJO) run tests/scheduler_test.kujo
	KUJO_BIN=$(KUJO) sh tests/scheduler_restart.sh
	$(KUJO) run tests/dns_provider_test.kujo

test: unit
	python3 tests/clamd_fixture_framing.py
	KUJO_BIN=$(KUJO) python3 tests/compact_output.py
	KUJO_BIN=$(KUJO) bash tests/migrations.sh
	KUJO_BIN=$(KUJO) python3 tests/query_index_migration.py
	KUJO_BIN=$(KUJO) python3 tests/sqlite_quarantine_snapshot.py
	KUJO_BIN=$(KUJO) bash tests/unsubscribe_key_rotation.sh
	KUJO_BIN=$(KUJO) bash tests/dns_provider_integration.sh
	KUJO_BIN=$(KUJO) bash tests/dkim_test.sh
	KUJO_BIN=$(KUJO) bash tests/inbound_dkim_verification.sh
	KUJO_BIN=$(KUJO) bash tests/inbound_dmarc_enforcement.sh
	KUJO_BIN=$(KUJO) bash tests/integration.sh
	KUJO_BIN=$(KUJO) bash tests/smtp_interop.sh
	KUJO_BIN=$(KUJO) bash tests/inbound_smtp_interop.sh
	KUJO_BIN=$(KUJO) bash tests/inbound_spf_preaccept.sh
	KUJO_BIN=$(KUJO) bash tests/smtp_submission_interop.sh
	KUJO_BIN=$(KUJO) bash tests/smtp_implicit_tls_submission.sh
	KUJO_BIN=$(KUJO) bash tests/api_integration.sh
	KUJO_BIN=$(KUJO) bash tests/http_blob_upload_recovery.sh
	KUJO_BIN=$(KUJO) bash tests/feedback_api_integration.sh
	KUJO_BIN=$(KUJO) bash tests/feedback_mime_integration.sh
	KUJO_BIN=$(KUJO) python3 tests/imf_interop.py
	KUJO_BIN=$(KUJO) python3 tests/imf_outbound_interop.py
	KUJO_BIN=$(KUJO) python3 tests/mime_interop.py
	KUJO_BIN=$(KUJO) bash tests/reputation_observed_integration.sh
	KUJO_BIN=$(KUJO) bash tests/provider_feedback_integration.sh
	KUJO_BIN=$(KUJO) bash tests/provider_reporter_integration.sh
	KUJO_BIN=$(KUJO) bash tests/spf_evaluation_integration.sh
	KUJO_BIN=$(KUJO) bash tests/tls_report_integration.sh
	KUJO_BIN=$(KUJO) bash tests/sdk_clients_test.sh
	KUJO_BIN=$(KUJO) bash tests/sdk_packaging.sh
	KUJO_BIN=$(KUJO) bash tests/mcp_server_integration.sh
	KUJO_BIN=$(KUJO) bash tests/tenant_isolation_integration.sh
	KUJO_BIN=$(KUJO) bash tests/abuse_limits_integration.sh
	bash tests/examples_test.sh
	KUJO_BIN=$(KUJO) bash tests/mta_sts_integration.sh
	KUJO_BIN=$(KUJO) bash tests/webhook_integration.sh
	KUJO_BIN=$(KUJO) python3 tests/webhook_lease_integration.py
	KUJO_BIN=$(KUJO) bash tests/webhook_key_rotation.sh
	KUJO_BIN=$(KUJO) bash tests/webhook_service.sh
	KUJO_BIN=$(KUJO) bash tests/routing_integration.sh
	KUJO_BIN=$(KUJO) python3 tests/routing_acceptance_interop.py
	KUJO_BIN=$(KUJO) bash tests/relay_integration.sh
	KUJO_BIN=$(KUJO) bash tests/delivery_crash_recovery.sh
	KUJO_BIN=$(KUJO) bash tests/delivery_ambiguity_campaign.sh
	KUJO_BIN=$(KUJO) bash tests/inbound_process_kill.sh
	KUJO_BIN=$(KUJO) bash tests/dmarc_report_integration.sh
	KUJO_BIN=$(KUJO) bash tests/dmarc_failure_integration.sh
	KUJO_BIN=$(KUJO) bash tests/compressed_dmarc_integration.sh
	KUJO_BIN=$(KUJO) bash tests/open_relay_integration.sh
	python3 tests/smtp_fixture_startup_test.py
	KUJO_BIN=$(KUJO) bash tests/smtp_concurrent_service.sh
	KUJO_BIN=$(KUJO) bash tests/smtp_streaming_data.sh
	KUJO_BIN=$(KUJO) bash tests/mime_streaming_file.sh
	KUJO_BIN=$(KUJO) bash tests/mime_transfer_decode.sh
	KUJO_BIN=$(KUJO) bash tests/inbound_mime_policy.sh
	KUJO_BIN=$(KUJO) bash tests/malware_scanner.sh
	KUJO_BIN=$(KUJO) bash tests/systemd_supervision.sh
	bash tests/launcher_scheduler_contract.sh
	bash tests/systemd_live_evidence.sh
	bash tests/sustained_hardening_evidence.sh
	bash tests/sustained_muzzle_evidence.sh
	KUJO_BIN=$(KUJO) bash tests/smtp_spool_recovery.sh
	KUJO_BIN=$(KUJO) bash tests/mime_outbound.sh
	KUJO_BIN=$(KUJO) bash tests/artifact_lifecycle.sh
	KUJO_BIN=$(KUJO) bash tests/evidence_retention.sh
	KUJO_BIN=$(KUJO) bash tests/https_service_integration.sh
	KUJO_BIN=$(KUJO) bash tests/https_service_security_integration.sh
	KUJO_BIN=$(KUJO) python3 tests/https_mutation_admission.py
	KUJO_BIN=$(KUJO) bash tests/doctor_profile_integration.sh
	KUJO_BIN=$(KUJO) bash tests/scheduler_destination.sh
	KUJO_BIN=$(KUJO) bash tests/scheduler_service.sh
	KUJO=$(KUJO) bash tests/postgres_cluster.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_control.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_tls.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_http.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_smtp_submission.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_scheduler.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_scheduler_race.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_projection_conflict.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_blob_lifecycle.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_s3_blob_lifecycle.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_reputation.sh
	KUJO_BIN=$(KUJO) bash tests/reputation_release_postgres.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_service.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_feedback.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_database_dr.sh

performance:
	KUJO_BIN=$(KUJO) bash tests/performance_load.sh

sustained-hardening:
	KUJO_BIN=$(KUJO) bash tests/sustained_hardening.sh

systemd-live-certification:
	bash tests/systemd_live_colima.sh

cluster:
	KUJO=$(KUJO) bash tests/postgres_cluster.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_control.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_tls.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_http.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_smtp_submission.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_scheduler.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_scheduler_race.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_projection_conflict.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_blob_lifecycle.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_s3_blob_lifecycle.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_reputation.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_service.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_feedback.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_database_dr.sh

cluster-http:
	KUJO=$(KUJO) bash tests/postgres_cluster_http.sh

cluster-reputation:
	KUJO=$(KUJO) bash tests/postgres_cluster_reputation.sh

cluster-service:
	KUJO=$(KUJO) bash tests/postgres_cluster_service.sh

cluster-feedback:
	KUJO=$(KUJO) bash tests/postgres_cluster_feedback.sh

cluster-control:
	KUJO=$(KUJO) bash tests/postgres_cluster_control.sh

cluster-blob-lifecycle:
	KUJO=$(KUJO) bash tests/postgres_cluster_blob_lifecycle.sh

cluster-database-dr:
	KUJO=$(KUJO) bash tests/postgres_cluster_database_dr.sh

cluster-tls:
	KUJO=$(KUJO) bash tests/postgres_cluster_tls.sh

smoke:
	KUJO_EMAIL_STATE_DIR=.email-test KUJO_EMAIL_NOW=2026-08-31T00:00:00Z $(KUJO) run src/main.kujo -- init example.com
	KUJO_BIN=$(KUJO) bash tests/doctor_profile_integration.sh

eval:
	KUJO_BIN=$(KUJO) $(KUJO) run $(EVAL_REPO)/main.kujo run eval.json --output-dir .eval-results --json

shared-blobs:
	KUJO_BIN=$(KUJO) bash tests/shared_blob_store.sh

s3-object-store:
	KUJO_BIN=$(KUJO) bash tests/s3_store_integration.sh
	KUJO=$(KUJO) bash tests/postgres_cluster_s3_blob_lifecycle.sh

verify: check test eval
	git diff --check

SDK_DIST ?= dist/sdk
sdk-packages:
	./tools/build_sdk_packages.sh $(SDK_DIST)
