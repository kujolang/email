#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1])),json.load(open(sys.argv[2])))' \
  "${repo_dir}/evidence/clamav-live/certification.json" \
  "${repo_dir}/schemas/clamav-certification.schema.json"
jq -e '.status == "pass" and .database.official_signatures_verified == true and .database.age_seconds <= .database.max_age_seconds and .adapter.interpreter_parity == true and .adapter.body_included == false and .adapter.path_included == false' \
  "${repo_dir}/evidence/clamav-live/certification.json" >/dev/null
