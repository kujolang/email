#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kujo_bin="${KUJO_BIN:-${repo_dir}/../kujo/target/release/kujo}"
output_dir="${KUJO_EMAIL_SUSTAINED_OUTPUT_DIR:-${repo_dir}/evidence/sustained-hardening}"
campaign_started_epoch="$(date +%s)"

mkdir -p "${output_dir}"

if [[ "${KUJO_EMAIL_SUSTAINED_AGGREGATE_ONLY:-0}" != "1" ]]; then
KUJO_BIN="${kujo_bin}" \
KUJO_EMAIL_PERFORMANCE_COUNT=64 \
KUJO_EMAIL_PERFORMANCE_CONCURRENCY=4 \
KUJO_EMAIL_PERFORMANCE_OUTPUT="${output_dir}/single-node.json" \
  bash "${repo_dir}/tests/performance_load.sh" >/dev/null

KUJO="${kujo_bin}" \
KUJO_EMAIL_CLUSTER_SUSTAINED_COUNT=32 \
KUJO_EMAIL_CLUSTER_SUSTAINED_CONCURRENCY=1 \
KUJO_EMAIL_CLUSTER_REPORT_PATH="${output_dir}/postgres-cluster.json" \
  bash "${repo_dir}/tests/postgres_cluster_scheduler_race.sh" >/dev/null

KUJO_BIN="${kujo_bin}" KUJO_EMAIL_PROTOCOL_FUZZ_OUTPUT="${output_dir}/protocol-fuzz.json" \
  bash "${repo_dir}/tests/protocol_fuzz_soak.sh" >/dev/null

FUZZ_SECONDS=120 \
KUJO_ROOT="${repo_dir}/../kujo" \
KUJO_EMAIL_NATIVE_FUZZ_OUTPUT="${output_dir}/native-fuzz.json" \
  bash "${repo_dir}/tests/native_binary_fuzz.sh" >/dev/null
fi

campaign_finished_epoch="$(date +%s)"
python3 - "${output_dir}" "$((campaign_finished_epoch - campaign_started_epoch))" \
  "${repo_dir}/schemas/performance-report.schema.json" \
  "${repo_dir}/schemas/postgres-cluster-sustained.schema.json" \
  "${repo_dir}/schemas/protocol-fuzz-soak.schema.json" \
  "${repo_dir}/schemas/native-fuzz-soak.schema.json" \
  "${repo_dir}/schemas/sustained-hardening.schema.json" <<'PY'
import hashlib, json, sys
import math
from pathlib import Path
import jsonschema

root = Path(sys.argv[1])
duration = int(sys.argv[2])
performance = json.loads((root / "single-node.json").read_text())
cluster = json.loads((root / "postgres-cluster.json").read_text())
protocol = json.loads((root / "protocol-fuzz.json").read_text())
native = json.loads((root / "native-fuzz.json").read_text())
duration = max(
    duration,
    math.ceil((performance["api"]["duration_ms"] + performance["smtp"]["duration_ms"] + performance["queue"]["duration_ms"]) / 1000)
    + cluster["duration_seconds"]
    + protocol["duration_seconds"]
    + native["duration_seconds"],
)
jsonschema.validate(performance, json.loads(Path(sys.argv[3]).read_text()))
jsonschema.validate(cluster, json.loads(Path(sys.argv[4]).read_text()))
jsonschema.validate(protocol, json.loads(Path(sys.argv[5]).read_text()))
jsonschema.validate(native, json.loads(Path(sys.argv[6]).read_text()))
assert performance["api"]["completed"] == 64 and performance["api"]["errors"] == 0
assert performance["smtp"]["completed"] == 64 and performance["smtp"]["errors"] == 0
assert performance["api"]["concurrency"] == performance["smtp"]["concurrency"] == 4
assert cluster["delivered_once"] == cluster["message_count"] == 32
assert cluster["guard_decisions_allowed"] == 32 and cluster["duplicate_attempts"] == 0
assert protocol["status"] == "pass" and protocol["runtime_parity"] is True and protocol["assertions"] == 20500
assert native["status"] == "pass" and native["crash_artifact_count"] == 0

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

receipt = {
    "schema": "dev.kujolang.email.sustained-hardening.v1",
    "status": "pass",
    "scope": "local sustained load and fuzz hardening",
    "duration_seconds": duration,
    "single_node": {
        "messages_per_surface": 64,
        "concurrency": performance["api"]["concurrency"],
        "api_errors": 0,
        "smtp_errors": 0,
        "report_sha256": sha(root / "single-node.json"),
    },
    "postgres_cluster": {
        "messages": 32,
        "nodes": 2,
        "duplicate_attempts": 0,
        "report_sha256": sha(root / "postgres-cluster.json"),
    },
    "protocol_fuzz": {
        "runs_per_runtime": 5,
        "assertions": 20500,
        "corpus_sha256": "8733e1d78309f50c017a7a56b7534ca4634f1b7bf9bcba14fa355ecf91987e93",
        "runtime_parity": True,
        "report_sha256": sha(root / "protocol-fuzz.json"),
    },
    "native_fuzz": {
        "targets": 2,
        "seconds_per_target": 120,
        "crash_artifacts": 0,
        "report_sha256": sha(root / "native-fuzz.json"),
    },
    "production_capacity_claim": False,
}
schema = json.loads(Path(sys.argv[7]).read_text())
jsonschema.validate(receipt, schema)
(root / "receipt.json").write_text(json.dumps(receipt, sort_keys=True, separators=(",", ":")) + "\n")
PY

printf 'sustained local hardening campaign passed\n'
