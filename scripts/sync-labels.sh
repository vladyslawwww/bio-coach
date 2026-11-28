#!/usr/bin/env bash
# Deterministically syncs canonical labels from .github/labels.json to GitHub via `gh`.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
require_cmd gh

cd "$REPO_ROOT"
python3 - "$REPO_ROOT/.github/labels.json" <<'PY'
import json
import subprocess
import sys

with open(sys.argv[1], "r", encoding="utf-8") as f:
    labels = json.load(f)

for label in labels:
    cmd = [
        "gh", "label", "create", label["name"],
        "--color", label["color"],
        "--description", label["description"],
        "--force",
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL)
print(f"Synced {len(labels)} canonical labels to GitHub.")
PY
