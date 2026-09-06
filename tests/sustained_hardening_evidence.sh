#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
evidence_dir="${repo_dir}/evidence/sustained-hardening"

python3 - "${repo_dir}" "${evidence_dir}" <<'PY'
import hashlib, json, sys
from pathlib import Path
import jsonschema

repo, evidence = map(Path, sys.argv[1:3])
performance = json.loads((evidence / "single-node.json").read_text())
cluster = json.loads((evidence / "postgres-cluster.json").read_text())
native = json.loads((evidence / "native-fuzz.json").read_text())
protocol = json.loads((evidence / "protocol-fuzz.json").read_text())
receipt = json.loads((evidence / "receipt.json").read_text())

for value, schema_name in (
    (performance, "performance-report.schema.json"),
    (cluster, "postgres-cluster-sustained.schema.json"),
    (protocol, "protocol-fuzz-soak.schema.json"),
    (native, "native-fuzz-soak.schema.json"),
    (receipt, "sustained-hardening.schema.json"),
):
    jsonschema.validate(value, json.loads((repo / "schemas" / schema_name).read_text()))

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

assert receipt["single_node"]["report_sha256"] == sha(evidence / "single-node.json")
assert receipt["postgres_cluster"]["report_sha256"] == sha(evidence / "postgres-cluster.json")
assert receipt["protocol_fuzz"]["report_sha256"] == sha(evidence / "protocol-fuzz.json")
assert receipt["native_fuzz"]["report_sha256"] == sha(evidence / "native-fuzz.json")
assert receipt["single_node"]["messages_per_surface"] == performance["api"]["completed"] == performance["smtp"]["completed"] == 64
assert performance["api"]["errors"] == performance["smtp"]["errors"] == 0
assert cluster["message_count"] == cluster["delivered_once"] == 32
assert cluster["duplicate_attempts"] == 0
assert native["max_total_time_seconds_per_target"] == 120
assert native["crash_artifact_count"] == 0 and native["timeout_or_oom"] is False
serialized = json.dumps([performance, cluster, native, receipt])
for forbidden in ("cluster-password", "shared-race-body", "credential.secret", "dkim-key.pem"):
    assert forbidden not in serialized
PY

printf 'sustained hardening evidence contract passed\n'
