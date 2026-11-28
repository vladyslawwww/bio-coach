#!/usr/bin/env bash
# Enforces always-loaded agent context budgets (adapted from pingdotgg/t3code).
# Prevents AGENTS.md bloat so small models stay sharp and never enter the Dumb Zone.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

python3 - "$REPO_ROOT" <<'PY'
from __future__ import annotations
import json
import os
import sys

repo_root = sys.argv[1]
budget_path = os.path.join(repo_root, ".agents", "context-budget.json")
with open(budget_path, "r", encoding="utf-8") as fh:
    budgets = json.load(fh)["maxBytes"]

errors: list[str] = []
total_bytes = 0

for rel_path, limit in sorted(budgets.items()):
    abs_path = os.path.join(repo_root, rel_path)
    if not os.path.isfile(abs_path):
        errors.append(f"Missing budgeted instruction file: {rel_path}")
        continue
    size = os.path.getsize(abs_path)
    total_bytes += size
    if size > limit:
        errors.append(
            f"{rel_path} is {size} bytes (budget: {limit} bytes). "
            "Move details to docs/ or encode the rule in SwiftLint/arch-check."
        )

if errors:
    for err in errors:
        sys.stderr.write(f"CONTEXT-BUDGET ERROR: {err}\n")
    sys.exit(1)

print(f"Agent context budget passed ({len(budgets)} files, {total_bytes} total bytes within limits).")
PY
