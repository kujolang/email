#!/usr/bin/env python3
"""Observe the real module at filesystem boundaries; inject competing publication.

No production test hooks or sleeps: the chmod observer checks the directory a
second writer could see while the first is paused immediately before chmod.
"""
import json
import os
from pathlib import Path
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
# A restrictive caller umask must not hide the create-before-chmod defect.
os.umask(0o022)
source = (repo / "src/blob_store.kujo").read_text()
assert "io_set_permissions(" in source
instrumented = source.replace("io_set_permissions(", "observe_permissions(")
instrumented = instrumented.replace("publish_directory_noreplace(", "competing_publish(")
harness = '''
func observe_permissions(path, mode) {
    let destination := env_or("CAS_FIXTURE","") + "/objects/" + sha256("tenant")
    if path_exists(destination) {
        assert(io_file_metadata(destination)["mode"] == 448,"tenant directory visible before private permissions")
    }
    return io_set_permissions(path,mode)
}
func competing_publish(source, destination) {
    let scenario := env_or("CAS_SCENARIO","")
    if scenario == "winner" || scenario == "unsafe" {
        create_dir(destination)
        if scenario == "winner" { io_set_permissions(destination,448) }
        else { io_set_permissions(destination,493) }
    }
    return publish_directory_noreplace(source,destination)
}
print(to_json(blob_store_public(blob_store_put_bytes(env_or("CAS_FIXTURE",""),"tenant","body"))))
'''
with tempfile.TemporaryDirectory(prefix="email-directory-publication-") as temporary:
    fixture = Path(temporary)
    program = fixture / "observed.kujo"
    program.write_text(instrumented + harness)
    for engine in ([], ["--interpreter"]):
        for scenario in ("normal", "winner", "unsafe"):
            root = fixture / (str(len(engine)) + scenario)
            root.mkdir(mode=0o700)
            (root / "objects").mkdir(mode=0o700)
            process = subprocess.run(
                [os.environ["KUJO_BIN"], "run", str(program), *engine, "--untrusted",
                 "--allow-fs-read", "--allow-fs-write", "--allow-fs-delete", "--allow-env-read"],
                cwd=repo, env=dict(os.environ, CAS_FIXTURE=str(root), CAS_SCENARIO=scenario),
                capture_output=True, text=True, timeout=60, check=True,
            )
            result = json.loads(process.stdout)
            assert result["ok"] == (scenario != "unsafe"), (engine, scenario, result)
            if scenario == "unsafe":
                assert result["code"] == "EMAIL_BLOB_STORE_TENANT_UNSAFE", result
            assert not list((root / "objects").glob(".tenant-*")), "staging cleanup"
print("CAS directory publication: six VM/interpreter boundary checks passed")
