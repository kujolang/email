#!/usr/bin/env bash
set -euo pipefail

bash tests/systemd_live_colima.sh
python3 -c 'import json,jsonschema,sys; jsonschema.validate(json.load(open(sys.argv[1])),json.load(open(sys.argv[2])))' \
  evidence/systemd-live/receipt.json schemas/systemd-live-certification.schema.json
git diff --check
