#!/usr/bin/env bash
# Deterministic Quota-Aware Model Router & Cross-Lab Reviewer Selector.
# Reads specs/model-hierarchy.json and outputs an ordered fallback chain respecting:
# - Never selecting --implementer-model OR any --exclude-model (independently enforced)
# - Failing closed on unknown --implementer-model for reviewer_and_uat
# - Preferring a different lab from --exclude-lab / implementer lab
# - Enforcing reviewer tier <= implementer tier (lower tier number = stronger capability)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

mode="route"
role=""
exclude_models=""
exclude_lab=""
impl_model=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --verify) mode="verify"; shift ;;
        --role) role="$2"; shift 2 ;;
        --exclude-model) exclude_models="${exclude_models:+${exclude_models},}$2"; shift 2 ;;
        --exclude-lab) exclude_lab="$2"; shift 2 ;;
        --implementer-model) impl_model="$2"; shift 2 ;;
        *) printf "Unknown flag: %s\n" "$1" >&2; exit 1 ;;
    esac
done

python3 - "$REPO_ROOT/specs/model-hierarchy.json" "$mode" "$role" "$exclude_models" "$exclude_lab" "$impl_model" <<'PY'
from __future__ import annotations
import json
import sys

spec_path, mode, role, exclude_models_raw, exclude_lab, impl_model = sys.argv[1:7]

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

excluded_set = {m.strip() for m in exclude_models_raw.split(",") if m.strip()}
impl_tier = 99

if impl_model:
    if impl_model not in models:
        if role == "reviewer_and_uat":
            sys.stderr.write(
                f"ERROR: Unknown implementer model '{impl_model}' for reviewer_and_uat; failing closed.\n"
            )
            sys.exit(1)
    else:
        excluded_set.add(impl_model)
        impl_tier = models[impl_model]["tier"]
        if not exclude_lab:
            exclude_lab = models[impl_model]["lab"]
elif role == "reviewer_and_uat":
    sys.stderr.write("ERROR: --implementer-model is required for reviewer_and_uat to prevent self-review.\n")
    sys.exit(1)

candidates = roles[role]["preferred"] + roles[role]["fallback"]
diff_lab: list[str] = []
same_lab: list[str] = []
seen: set[str] = set()

for mid in candidates:
    if mid in seen or mid in excluded_set:
        continue
    seen.add(mid)
    info = models[mid]
    if role == "reviewer_and_uat" and info["tier"] > impl_tier:
        continue
    if exclude_lab and info["lab"] == exclude_lab:
        if role == "reviewer_and_uat":
            continue
        same_lab.append(mid)
    else:
        diff_lab.append(mid)

ordered = diff_lab if (role == "reviewer_and_uat" or exclude_lab) else (diff_lab + same_lab)
if not ordered:
    sys.stderr.write(f"No eligible model found for role '{role}' (excluded={sorted(excluded_set)}).\n")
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
