"""Check the retained release acceptance receipt and its implementation binding.

An intentional implementation change requires rerunning the affected verification
and updating the receipt; never refresh hashes alone to make this gate pass.
"""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
# Keep discovery compact; detailed evidence belongs in linked audit artifacts.
# Intentional growth requires reviewing this budget, not removing required context.
assert len((root / "agent/HANDOFF.md").read_bytes()) <= 2048
evidence = root / "evidence/quarantine-release"
receipt = json.loads((evidence / "acceptance.json").read_text())
assert receipt["schema"] == "dev.kujolang.email.quarantine-release-acceptance.v1"
assert receipt["external_certification_completed"] is False
assert receipt["full_verification"]["exit_code"] == 0
assert receipt["product_eval"] == {"passed": 142, "failed": 0, "skipped": 0}
assert receipt["postgres_process_kill_engines"] == ["vm", "interpreter"]
assert receipt["workcell"]["passed"] is True
assert receipt["workcell"]["integrity_verified"] is True
assert receipt["workcell"]["cleanup_status"] == "complete"
assert receipt["workcell"]["network"] == "none"
assert receipt["workcell"]["kujo_invocations"] == 31
assert receipt["workcell"]["controlled_child_invocations"] == 14
runtime_source = receipt["runtime"]["source_commit"]
assert isinstance(runtime_source, str) and len(runtime_source) == 40
assert all(character in "0123456789abcdef" for character in runtime_source)
assert receipt["workcell"]["runtime_source_commit"] == runtime_source
assert receipt["fence"] == {"violations": 0, "warnings": 0, "skipped_imports": 0}
assert receipt["strict_specs"] == ["email-v1", "quarantine-release", "sdk-boundary-hardening", "scheduler-finite-budget", "credential-identity", "webhook-lease-fencing"]
assert receipt["packwrite_passed"] is True
required = {
    "src/reputation_release.kujo", "src/main.kujo", "src/cluster.kujo",
    "src/cluster_reputation.kujo", "src/scheduler.kujo",
    "src/cluster_database_dr.kujo", "schemas/reputation-release.schema.json",
    "tests/reputation_release_cases.kujo", "tests/reputation_release_cli.py",
    "tests/reputation_release_sqlite.py", "tests/reputation_release_postgres.kujo",
    "tests/reputation_release_postgres.sh", "tests/reputation_release_crash.py",
    "tests/reputation_release_isolated.sh", "tests/workcell_hostile.sh",
    "tests/postgres_cluster_database_dr.sh", "tests/migrations.sh", "eval.json",
    "tests/smtp_concurrent_service.sh", "tests/fixtures/concurrent-inbound-dmarc.json",
    "sdk/kujo/email.kujo", "sdk/python/kujo_email.py", "sdk/typescript/index.ts",
    "tests/sdk_failure_contract.py", "tests/sdk_failure_contract.cjs",
    "tests/sdk_transport_security.cjs", "tests/sdk_kujo_test.kujo",
    "tests/scheduler_service.sh",
    "tests/scheduler_restart.sh", "tests/scheduler_restart_cases.kujo",
    "tests/scheduler_restart_child.kujo",
    "src/blob_store.kujo", "tests/shared_blob_store.sh",
    "src/credential_auth.kujo", "tests/credential_auth_test.kujo",
    "tests/cluster_control_runtime_test.kujo", "tests/sdk_fragmented_response.cjs",
    "specs/credential-identity.spec.json",
    "src/webhook.kujo", "tests/webhook_lease_test.kujo", "tests/webhook_lease_integration.py",
    "specs/webhook-lease-fencing.spec.json",
    "tests/smtp_fixture_setup.py", "tests/smtp_fixture.py", "tests/smtp_multi_fixture.py",
    "tests/smtp_fixture_startup_test.py", "tests/smtp_interop.sh",
    "tests/blob_directory_publication.sh", "tests/blob_directory_publication_cases.kujo",
}
assert required <= receipt["inputs"].keys()
for relative, expected in receipt["inputs"].items():
    path = Path(relative)
    assert not path.is_absolute() and ".." not in path.parts
    assert hashlib.sha256((root / path).read_bytes()).hexdigest() == expected, relative
print("Quarantine release acceptance evidence: passed (local fixtures only)")
