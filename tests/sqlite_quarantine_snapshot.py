"""Call the actual private snapshot writer with an evaluation made before quarantine."""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
KUJO = os.environ.get("KUJO_BIN", str(ROOT.parent / "kujo/target/release/kujo"))
source = (ROOT / "src/main.kujo").read_text()
entry = "\nlet argv := args()\n"
assert source.count(entry) == 1, "CLI entry changed; update the private-function test harness"
# Preserve every production declaration verbatim; replace only CLI dispatch.
probe = source.split(entry)[0] + '''
let probe_db := open_db()
let probe_policy := {"baseline_rate_per_hour":1000,"baseline_concurrency":20}
let probe_stale := reputation_evaluate("HEALTHY",{"attempted":1000,"accepted":1000,"deferred":0,"hard_bounces":0,"complaints":0,"auth_failures":0,"prior_baseline_attempted":1000,"healthy_windows":3},probe_policy)
let probe_quarantine := reputation_evaluate("HEALTHY",{"attempted":1000,"accepted":999,"deferred":0,"hard_bounces":0,"complaints":0,"auth_failures":1,"prior_baseline_attempted":1000,"healthy_windows":0},probe_policy)
let probe_first := reputation_snapshot_apply(probe_db,"default","example.com","apple","notification",probe_quarantine,"2026-09-07T00:00:00Z","sticky-quarantine")
assert(probe_first["ok"],"quarantine persists")
let probe_global := reputation_snapshot_apply(probe_db,"default","example.com","all","all",probe_stale,"2026-09-07T00:00:01Z","global-health")
assert(probe_global["ok"],"healthy global fallback does not mutate scoped quarantine")
assert(reputation_current_state(probe_db,"default","example.com","apple","notification") == "QUARANTINED","scope priority agrees with scheduler despite newer global snapshot")
let probe_rejected := reputation_snapshot_apply(probe_db,"default","example.com","apple","notification",probe_stale,"2026-09-07T00:00:02Z","stale-release")
assert(probe_rejected["ok"] == false && probe_rejected["code"] == "REPUTATION_MANUAL_RELEASE_REQUIRED","stale evaluation cannot overwrite quarantine")
assert(reputation_current_state(probe_db,"default","example.com","apple","notification") == "QUARANTINED","authoritative quarantine survives")
assert(db_query(probe_db,"SELECT COUNT(*) AS count FROM reputation_snapshots WHERE source_key='stale-release'",[])[0]["count"] == 0,"failed apply creates no snapshot")
let probe_replay := reputation_snapshot_apply(probe_db,"default","example.com","apple","notification",probe_quarantine,"2026-09-07T00:00:03Z","sticky-quarantine")
assert(probe_replay["ok"] && probe_replay["idempotent_replay"],"replay works after rejection")
let probe_provider := reputation_snapshot_apply(probe_db,"default","example.com","google","transactional",probe_stale,"2026-09-07T00:00:04Z","provider-before-global")
assert(probe_provider["ok"],"healthy provider policy persists before global quarantine")
let probe_global_quarantine := reputation_snapshot_apply(probe_db,"default","example.com","all","all",probe_quarantine,"2026-09-07T00:00:05Z","global-quarantine")
assert(probe_global_quarantine["ok"],"global quarantine persists")
let probe_guard := scheduler_delivery_guard(probe_db,{"id":"probe","tenant_id":"default","sender":"sender@example.com","provider":"google","kind":"transactional","ip_pool_id":null},100)
assert(probe_guard["allowed"] == false && probe_guard["code"] == "DELIVERY_REPUTATION_QUARANTINED","global quarantine overrides older healthy provider policy at delivery")
assert(reputation_current_state(probe_db,"default","example.com","google","transactional") == "QUARANTINED","evaluation and delivery see the same global quarantine")
assert(reputation_snapshot_apply(probe_db,"default","example.com","google","transactional",probe_stale,"2026-09-07T00:00:06Z","global-escape")["ok"] == false,"automatic scoped write cannot evade global quarantine")
// Seed the legacy automatic bypass directly in this disposable fixture.
// There is no authorized release operation that would justify clearing it.
db_execute(probe_db,"INSERT INTO reputation_snapshots (id,tenant_id,domain,destination,message_kind,prior_state,state,metrics_json,reason_codes_json,limits_json,manual_release_required,source_key,result_json,created_at) SELECT 'legacy-release',tenant_id,domain,destination,message_kind,prior_state,state,metrics_json,reason_codes_json,limits_json,manual_release_required,'legacy-release',result_json,'2026-09-07T00:00:07Z' FROM reputation_snapshots WHERE source_key='global-health'",[])
assert(reputation_current_state(probe_db,"default","example.com","google","transactional") == "QUARANTINED","legacy healthy history cannot masquerade as an authorized release")
assert(scheduler_delivery_guard(probe_db,{"id":"probe","tenant_id":"default","sender":"sender@example.com","provider":"google","kind":"transactional","ip_pool_id":null},100)["allowed"] == false,"delivery remains denied after a legacy automatic bypass")
db_close(probe_db)
print("SQLite stale-snapshot regression passed")
'''
(ROOT / ".muzzle/reports").mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=ROOT / ".muzzle/reports", prefix="quarantine-") as directory:
    fixture = Path(directory)
    harness = fixture / "snapshot.kujo"
    harness.write_text(probe)
    outputs = []
    for mode in ([], ["--interpreter"]):
        state = fixture / ("interpreter" if mode else "vm")
        env = {**os.environ, "KUJO_EMAIL_STATE_DIR": str(state), "KUJO_EMAIL_NOW": "2026-09-07T00:00:00Z"}
        subprocess.run([str(ROOT / "bin/kujo-email"), "init", "example.com", "--compact"], env=env, check=True, capture_output=True, timeout=120)
        result = subprocess.run([KUJO, "run", *mode, str(harness)], cwd=ROOT, env=env, capture_output=True, timeout=120)
        assert result.returncode == 0, result.stdout + result.stderr
        outputs.append(result.stdout)
    assert outputs[0] == outputs[1], "VM/interpreter snapshot behavior differs"
print("SQLite stale-snapshot regression: both engines passed")
