#!/usr/bin/env bash
# Resume the remaining suites after the retained 2026-09-06 full-run prefix.
# This is slice evidence, not a replacement for make verify.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KUJO_BIN="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
KUJO_BIN="${KUJO_BIN}" bash tests/smtp_concurrent_service.sh
KUJO_BIN="${KUJO_BIN}" bash tests/smtp_streaming_data.sh
KUJO_BIN="${KUJO_BIN}" bash tests/mime_streaming_file.sh
KUJO_BIN="${KUJO_BIN}" bash tests/mime_transfer_decode.sh
KUJO_BIN="${KUJO_BIN}" bash tests/inbound_mime_policy.sh
KUJO_BIN="${KUJO_BIN}" bash tests/malware_scanner.sh
KUJO_BIN="${KUJO_BIN}" bash tests/systemd_supervision.sh
bash tests/launcher_scheduler_contract.sh
bash tests/systemd_live_evidence.sh
bash tests/sustained_hardening_evidence.sh
bash tests/sustained_muzzle_evidence.sh
KUJO_BIN="${KUJO_BIN}" bash tests/smtp_spool_recovery.sh
KUJO_BIN="${KUJO_BIN}" bash tests/mime_outbound.sh
KUJO_BIN="${KUJO_BIN}" bash tests/artifact_lifecycle.sh
KUJO_BIN="${KUJO_BIN}" bash tests/evidence_retention.sh
KUJO_BIN="${KUJO_BIN}" bash tests/https_service_integration.sh
KUJO_BIN="${KUJO_BIN}" bash tests/https_service_security_integration.sh
KUJO_BIN="${KUJO_BIN}" python3 tests/https_mutation_admission.py
KUJO_BIN="${KUJO_BIN}" bash tests/doctor_profile_integration.sh
KUJO_BIN="${KUJO_BIN}" bash tests/scheduler_destination.sh
KUJO_BIN="${KUJO_BIN}" bash tests/scheduler_service.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_control.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_tls.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_http.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_smtp_submission.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_scheduler.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_scheduler_race.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_projection_conflict.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_blob_lifecycle.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_s3_blob_lifecycle.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_reputation.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_service.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_feedback.sh
KUJO="${KUJO_BIN}" bash tests/postgres_cluster_database_dr.sh
