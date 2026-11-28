#!/usr/bin/env bash
# Deterministic Feature Map & State/Flow/Action-Sequence Verifier (Layer 1 + UAT Planner).
# 1. Verifies bidirectional sync between specs/feature-map.json and SwiftUI AccessibilityIDs & AppLaunchScenario.
# 2. Enforces baseline state coverage (empty, populated, offline, error) + reverse-state transitions on every screen.
# 3. Computes minimal action-sequence paths covering 100% of declared states & transition edges for UAT reviewers.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/.build/reports"

python3 - "$REPO_ROOT" <<'PY'
from __future__ import annotations
from collections import defaultdict, deque
import json
import os
import re
import sys

repo_root = sys.argv[1]
map_path = os.path.join(repo_root, "specs", "feature-map.json")
ios_src = os.path.join(repo_root, "Apps", "BioCoachIOS", "Sources")
errors: list[str] = []

if not os.path.isfile(map_path):
    sys.stderr.write("FEATURE-MAP ERROR: Missing specs/feature-map.json\n")
    sys.exit(1)

with open(map_path, "r", encoding="utf-8") as fh:
    fmap = json.load(fh)

# Collect real AccessibilityIDs and AppLaunchScenario cases from Apps/BioCoachIOS/Sources.
code_ids: set[str] = set()
code_scenarios: set[str] = set()
ID_RE = re.compile(r'"(biocoach\.[a-zA-Z0-9_.-]+)"')
CASE_RE = re.compile(r"^\s*case\s+([a-zA-Z0-9_]+)\b")

for root, _, files in os.walk(ios_src):
    for fname in sorted(files):
        if not fname.endswith(".swift"):
            continue
        with open(os.path.join(root, fname), "r", encoding="utf-8") as fh:
            content = fh.read()
        code_ids.update(ID_RE.findall(content))
        if fname == "AppLaunchScenario.swift":
            for line in content.splitlines():
                m = CASE_RE.match(line)
                if m:
                    code_scenarios.add(m.group(1))

declared_ids: set[str] = set()
declared_scenarios: set[str] = set()
required_baseline = set(fmap.get("requiredBaselineStates", ["empty", "populated", "offline", "error"]))

checklist_lines: list[str] = [
    "# Autonomous UAT state, flow, and action-sequence checklist",
    "",
    "Generated deterministically from `specs/feature-map.json`. Reviewer agents must execute every state and action sequence below on the running iOS Simulator build and record evidence.",
    "",
]

summary_screens = []

for screen in fmap.get("screens", []):
    sid = screen["id"]
    fdoc = screen.get("featureDoc", "")
    if not fdoc or not os.path.isfile(os.path.join(repo_root, fdoc)):
        errors.append(f"Screen '{sid}' references missing featureDoc '{fdoc}'.")

    s_ids = set(screen.get("accessibilityIDs", []))
    declared_ids.update(s_ids)

    states = {st["id"]: st for st in screen.get("states", [])}
    missing_baseline = sorted(required_baseline - set(states.keys()))
    if missing_baseline:
        errors.append(f"Screen '{sid}' is missing required baseline states: {', '.join(missing_baseline)}")

    for st in screen.get("states", []):
        scen = st.get("scenario")
        if scen is not None:
            declared_scenarios.add(scen)
            if scen not in code_scenarios:
                errors.append(f"Screen '{sid}' state '{st['id']}' uses undeclared AppLaunchScenario '{scen}'.")
        for vis in st.get("expectedVisible", []):
            if vis not in s_ids:
                errors.append(f"Screen '{sid}' state '{st['id']}' expects undeclared accessibilityID '{vis}'.")

    transitions = screen.get("transitions", [])
    if not any(tr.get("isReverseState") for tr in transitions):
        errors.append(f"Screen '{sid}' must declare at least one reverse-state transition (undo/edit/delete/retry).")

    adj: dict[str, list[dict]] = defaultdict(list)
    for tr in transitions:
        if tr["from"] not in states or tr["to"] not in states:
            errors.append(f"Screen '{sid}' transition '{tr['id']}' references unknown state.")
            continue
        if tr["action"].startswith("tap:"):
            target_id = tr["action"].split(":", 1)[1]
            if target_id not in s_ids:
                errors.append(f"Screen '{sid}' transition '{tr['id']}' taps undeclared ID '{target_id}'.")
        adj[tr["from"]].append(tr)

    # Compute deterministic shortest path to cover every transition edge from a launchable scenario state.
    launchable = [st_id for st_id, st in states.items() if st.get("scenario") in code_scenarios]
    covered_edges: set[str] = set()
    sequences: list[dict] = []

    for tr in transitions:
        start_state = tr["from"]
        if start_state in launchable:
            seq = {
                "scenario": states[start_state]["scenario"],
                "steps": [f"launch --biocoach-scenario {states[start_state]['scenario']}", tr["action"]],
                "endState": tr["to"],
                "transitionId": tr["id"],
            }
            sequences.append(seq)
            covered_edges.add(tr["id"])
        else:
            # BFS from any launchable state to reach `start_state`, then execute `tr`.
            found_path = None
            for seed in launchable:
                q: deque[tuple[str, list[dict]]] = deque([(seed, [])])
                seen = {seed}
                while q:
                    cur, path = q.popleft()
                    if cur == start_state:
                        found_path = (seed, path)
                        break
                    for edge in adj.get(cur, []):
                        if edge["to"] not in seen:
                            seen.add(edge["to"])
                            q.append((edge["to"], path + [edge]))
                if found_path is not None:
                    break
            if found_path is None:
                errors.append(f"Screen '{sid}' transition '{tr['id']}' is unreachable from any launchable scenario.")
            else:
                seed_state, prefix = found_path
                steps = [f"launch --biocoach-scenario {states[seed_state]['scenario']}"]
                steps.extend(e["action"] for e in prefix)
                steps.append(tr["action"])
                sequences.append({
                    "scenario": states[seed_state]["scenario"],
                    "steps": steps,
                    "endState": tr["to"],
                    "transitionId": tr["id"],
                })
                covered_edges.add(tr["id"])

    checklist_lines.append(f"## Screen: `{sid}` ({screen['name']})")
    checklist_lines.append("")
    checklist_lines.append("### Reachable states (launch scenarios and derived states)")
    for st in screen.get("states", []):
        scen_tag = f"`--biocoach-scenario {st['scenario']}`" if st.get("scenario") else "derived via action"
        checklist_lines.append(
            f"- [ ] State `{st['id']}` ({scen_tag}): {st['expectation']}"
        )
    checklist_lines.append("")
    checklist_lines.append("### Action sequences (100% transition edge coverage)")
    for seq in sequences:
        chain = " -> ".join(seq["steps"])
        checklist_lines.append(f"- [ ] `{seq['transitionId']}`: `{chain}` => verify state `{seq['endState']}`")
    checklist_lines.append("")

    summary_screens.append({
        "id": sid,
        "states": len(states),
        "transitions": len(transitions),
        "coveredTransitions": len(covered_edges),
        "sequences": sequences,
    })

# Bidirectional AccessibilityID drift check.
undocumented_ids = sorted(code_ids - declared_ids)
stale_ids = sorted(declared_ids - code_ids)
if undocumented_ids:
    errors.append(
        "UI AccessibilityIDs missing from specs/feature-map.json: " + ", ".join(undocumented_ids)
    )
if stale_ids:
    errors.append(
        "Stale AccessibilityIDs in specs/feature-map.json not found in BioCoachIOS sources: " + ", ".join(stale_ids)
    )

unused_scenarios = sorted(code_scenarios - declared_scenarios)
if unused_scenarios:
    errors.append(
        "AppLaunchScenario cases missing from specs/feature-map.json: " + ", ".join(unused_scenarios)
    )

report = {
    "screens": summary_screens,
    "accessibilityIDsVerified": len(code_ids),
    "scenariosVerified": len(code_scenarios),
    "violations": errors,
    "passed": len(errors) == 0,
}

with open(os.path.join(repo_root, ".build", "reports", "feature-map-report.json"), "w", encoding="utf-8") as fh:
    json.dump(report, fh, indent=2)
with open(os.path.join(repo_root, ".build", "reports", "feature-map-checklist.md"), "w", encoding="utf-8") as fh:
    fh.write("\n".join(checklist_lines) + "\n")

if errors:
    for err in errors:
        sys.stderr.write(f"FEATURE-MAP ERROR: {err}\n")
    sys.stderr.write(f"Feature map verification failed with {len(errors)} violation(s).\n")
    sys.exit(1)

total_states = sum(s["states"] for s in summary_screens)
total_edges = sum(s["transitions"] for s in summary_screens)
print(
    f"Feature map verified ({len(summary_screens)} screen(s), {total_states} states, "
    f"{total_edges}/{total_edges} transitions covered, {len(code_ids)} AccessibilityIDs synced)."
)
PY
