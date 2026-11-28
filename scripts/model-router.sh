#!/usr/bin/env bash
# Deterministic Quota-Aware Model Router & Cross-Lab Reviewer Selector.
# Reads specs/model-hierarchy.json and outputs an ordered fallback chain respecting:
# - Never selecting the same model as --exclude-model (hard requirement for review)
# - Preferring a different lab from --exclude-lab
# - Enforcing reviewer tier <= implementer tier (lower tier number = stronger capability)
#
# Usage:
#   ./scripts/model-router.sh --role <role> [--exclude-model <id>] [--exclude-lab <lab>] [--implementer-model <id>]
#   ./scripts/model-router.sh --verify
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

mode="route"
role=""
exclude_model=""
exclude_lab=""
impl_model=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --verify) mode="verify"; shift ;;
        --role) role="$2"; shift 2 ;;
        --exclude-model) exclude_model="$2"; shift 2 ;;
        --exclude-lab) exclude_lab="$2"; shift 2 ;;
        --implementer-model) impl_model="$2"; shift 2 ;;
        *) printf "Unknown flag: %s\n" "$1" >&2; exit 1 ;;
    esac
done

python3 - "$REPO_ROOT/specs/model-hierarchy.json" "$mode" "$role" "$exclude_model" "$exclude_lab" "$impl_model" <<'PY'
from __future__ import annotations
import json
import sys

spec_path, mode, role, exclude_model, exclude_lab, impl_model = sys.argv[1:7]

with open(spec_path, "r", encoding="utf-8") as fh:
    spec = json.load(fh)

models = spec["models"]
roles = spec["roles"]
excluded_burn = set(spec["policy"].get("excludedHighBurnModels", []))

if mode == "verify":
    errors: list[str] = []
    for rname, rcfg in roles.items():
        chain = rcfg.get("preferred", []) + rcfg.get("fallback", [])
        if not chain:
            errors.append(f"Role '{rname}' has an empty model chain.")
        for mid in chain:
            if mid not in models:
                errors.append(f"Role '{rname}' references unknown model '{mid}'.")
            if mid in excluded_burn:
                errors.append(f"Role '{rname}' includes excluded high-burn model '{mid}'.")
    if errors:
        for e in errors:
            sys.stderr.write(f"MODEL-HIERARCHY ERROR: {e}\n")
        sys.exit(1)
    print(f"Model hierarchy verified ({len(models)} models, {len(roles)} roles, 0 high-burn leaks).")
    sys.exit(0)

if role not in roles:
    sys.stderr.write(f"Unknown role '{role}'. Valid roles: {', '.join(sorted(roles))}\n")
    sys.exit(1)

if impl_model and impl_model in models:
    if not exclude_model:
        exclude_model = impl_model
    if not exclude_lab:
        exclude_lab = models[impl_model]["lab"]

impl_tier = models[impl_model]["tier"] if impl_model in models else 99

candidates = roles[role]["preferred"] + roles[role]["fallback"]
diff_lab: list[str] = []
same_lab: list[str] = []

for mid in candidates:
    if mid == exclude_model:
        continue
    info = models[mid]
    if role == "reviewer_and_uat" and info["tier"] > impl_tier:
        continue
    if exclude_lab and info["lab"] == exclude_lab:
        same_lab.append(mid)
    else:
        diff_lab.append(mid)

ordered = diff_lab + same_lab
if not ordered:
    sys.stderr.write(f"No eligible model found for role '{role}' (excluded model={exclude_model}).\n")
    sys.exit(1)

result = [
    {
        "model": mid,
        "provider": models[mid]["provider"],
        "lab": models[mid]["lab"],
        "tier": models[mid]["tier"],
        "quotaClass": models[mid]["quotaClass"],
    }
    for mid in ordered
]
print(json.dumps(result, indent=2))
PY
