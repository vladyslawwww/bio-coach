#!/usr/bin/env bash
# Deterministic Feature Map & State/Flow/Action-Sequence Verifier (Layer 1 + UAT Planner).
# 1. Verifies bidirectional sync between specs/feature-map.json and ACTUAL SwiftUI
#    `.accessibilityIdentifier(...)` call sites + AppLaunchScenario cases.
# 2. Rejects duplicate state/transition IDs, tap targets not visible in their source state,
#    and ANY unreachable declared state via a single multi-source BFS seeded from all scenarios.
# 3. Generates globally shortest action-sequence paths covering 100% of reachable states & edges.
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

# Step 1: Parse AccessibilityID constant definitions AND actual `.accessibilityIdentifier(...)` call sites.
const_map: dict[str, str] = {}
bound_ids: set[str] = set()
code_scenarios: set[str] = set()

CONST_RE = re.compile(r'static\s+let\s+([A-Za-z0-9_]+)\s*=\s*"(biocoach\.[a-zA-Z0-9_.-]+)"')
CALL_CONST_RE = re.compile(r"\.accessibilityIdentifier\(\s*AccessibilityID\.([A-Za-z0-9_]+)\s*\)")
CALL_LIT_RE = re.compile(r'\.accessibilityIdentifier\(\s*"(biocoach\.[a-zA-Z0-9_.-]+)"\s*\)')
CASE_RE = re.compile(r"^\s*case\s+([a-zA-Z0-9_]+)\b")

def strip_swift_comments(source: str) -> str:
    """Strip Swift // line comments and nested /* ... */ block comments while preserving newlines."""
    out: list[str] = []
    i = 0
    n = len(source)
    block_depth = 0
    in_string = False
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if block_depth > 0:
            if ch == "/" and nxt == "*":
                block_depth += 1
                i += 2
            elif ch == "*" and nxt == "/":
                block_depth -= 1
                i += 2
            else:
                if ch == "\n":
                    out.append("\n")
                i += 1
            continue
        if in_string:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(nxt)
                i += 2
                continue
            if ch == '"':
                in_string = False
            i += 1
            continue
        if ch == '"':
            in_string = True
            out.append(ch)
            i += 1
        elif ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
        elif ch == "/" and nxt == "*":
            block_depth = 1
            i += 2
        else:
            out.append(ch)
            i += 1
    return "".join(out)


swift_files: list[str] = []
for root, dirs, files in os.walk(ios_src):
    dirs.sort()
    for fname in sorted(files):
        if fname.endswith(".swift"):
            swift_files.append(os.path.join(root, fname))

cleaned_sources: dict[str, str] = {}
for abs_path in swift_files:
    with open(abs_path, "r", encoding="utf-8") as fh:
        content = strip_swift_comments(fh.read())
    cleaned_sources[abs_path] = content
    for prop, val in CONST_RE.findall(content):
        const_map[prop] = val
    if os.path.basename(abs_path) == "AppLaunchScenario.swift":
        for line in content.splitlines():
            m = CASE_RE.match(line)
            if m:
                code_scenarios.add(m.group(1))

for abs_path in swift_files:
    content = cleaned_sources[abs_path]
    for prop in CALL_CONST_RE.findall(content):
        if prop in const_map:
            bound_ids.add(const_map[prop])
        else:
            errors.append(f"{os.path.relpath(abs_path, repo_root)}: AccessibilityID.{prop} is unbound.")
    for lit in CALL_LIT_RE.findall(content):
        bound_ids.add(lit)

declared_ids: set[str] = set()
declared_scenarios: set[str] = set()
required_baseline = set(fmap.get("requiredBaselineStates", ["empty", "populated", "offline", "error"]))

checklist_lines: list[str] = [
    "# Autonomous UAT state, flow, and action-sequence checklist",
    "",
    "Generated deterministically from `specs/feature-map.json`. Reviewer agents must execute every state and globally shortest action sequence below on the running iOS Simulator build and record evidence.",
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
    interactive_ids = set(screen.get("interactiveIDs", []))
    if not interactive_ids:
        errors.append(f"Screen '{sid}' must declare non-empty interactiveIDs.")
    unknown_interactive = sorted(interactive_ids - s_ids)
    if unknown_interactive:
        errors.append(
            f"Screen '{sid}' declares interactiveIDs not in accessibilityIDs: {', '.join(unknown_interactive)}"
        )

    states: dict[str, dict] = {}
    for st in screen.get("states", []):
        st_id = st["id"]
        if st_id in states:
            errors.append(f"Screen '{sid}' declares duplicate state ID '{st_id}'.")
            continue
        states[st_id] = st
        scen = st.get("scenario")
        if scen is not None:
            declared_scenarios.add(scen)
            if scen not in code_scenarios:
                errors.append(f"Screen '{sid}' state '{st_id}' uses undeclared AppLaunchScenario '{scen}'.")
        for vis in st.get("expectedVisible", []):
            if vis not in s_ids:
                errors.append(f"Screen '{sid}' state '{st_id}' expects undeclared accessibilityID '{vis}'.")

    missing_baseline = sorted(required_baseline - set(states.keys()))
    if missing_baseline:
        errors.append(f"Screen '{sid}' is missing required baseline states: {', '.join(missing_baseline)}")

    transitions = screen.get("transitions", [])
    if not any(tr.get("isReverseState") for tr in transitions):
        errors.append(f"Screen '{sid}' must declare at least one reverse-state transition (undo/edit/delete/retry).")

    seen_tr_ids: set[str] = set()
    valid_transitions: list[dict] = []
    adj: dict[str, list[dict]] = defaultdict(list)
    allowed_action_prefixes = ("tap:", "adjust:", "input:")
    for tr in transitions:
        tid = tr["id"]
        if tid in seen_tr_ids:
            errors.append(f"Screen '{sid}' declares duplicate transition ID '{tid}'.")
            continue
        seen_tr_ids.add(tid)
        if tr["from"] not in states or tr["to"] not in states:
            errors.append(f"Screen '{sid}' transition '{tid}' references unknown state.")
            continue
        edge_valid = True
        action = tr["action"]
        if not action.startswith(allowed_action_prefixes):
            errors.append(
                f"Screen '{sid}' transition '{tid}' uses unsupported action '{action}' "
                f"(expected prefix in {', '.join(allowed_action_prefixes)})."
            )
            edge_valid = False
        else:
            target_id = action.split(":", 1)[1]
            if target_id not in s_ids:
                errors.append(f"Screen '{sid}' transition '{tid}' targets undeclared ID '{target_id}'.")
                edge_valid = False
            elif target_id not in states[tr["from"]].get("expectedVisible", []):
                errors.append(
                    f"Screen '{sid}' transition '{tid}' targets '{target_id}' which is not expectedVisible in state '{tr['from']}'."
                )
                edge_valid = False
        if not edge_valid:
            continue
        valid_transitions.append(tr)
        adj[tr["from"]].append(tr)

    # Enforce every non-terminal state declares at least one visible interactive control,
    # every visible interactive control has a modeled outgoing action (tap/adjust/input), and
    # every declared interactiveID is exercised by at least one valid transition.
    exercised_interactive: set[str] = set()
    for st_id, st in states.items():
        outgoing_targets = {
            e["action"].split(":", 1)[1]
            for e in adj.get(st_id, [])
            if e["action"].startswith(allowed_action_prefixes)
        }
        exercised_interactive.update(outgoing_targets)
        visible_interactive = [
            vis_id for vis_id in st.get("expectedVisible", []) if vis_id in interactive_ids
        ]
        if not visible_interactive and not st.get("isTerminal", False):
            errors.append(
                f"Screen '{sid}' state '{st_id}' declares no visible interactive control (missing modeled actions)."
            )
        if not st.get("isTerminal", False):
            for vis_id in visible_interactive:
                if vis_id not in outgoing_targets:
                    errors.append(
                        f"Screen '{sid}' state '{st_id}' renders interactive control '{vis_id}' with no modeled transition."
                    )

    unexercised_interactive = sorted(interactive_ids - exercised_interactive)
    if unexercised_interactive:
        errors.append(
            f"Screen '{sid}' interactive controls never exercised by any valid transition: {', '.join(unexercised_interactive)}"
        )

    # Single multi-source BFS seeded simultaneously with all launchable states for globally shortest paths.
    shortest_to: dict[str, tuple[str, list[dict]]] = {}
    q: deque[str] = deque()
    for st_id, st in states.items():
        scen = st.get("scenario")
        if scen is not None and scen in code_scenarios:
            shortest_to[st_id] = (scen, [])
            q.append(st_id)

    while q:
        cur = q.popleft()
        seed_scen, path = shortest_to[cur]
        for edge in adj.get(cur, []):
            nxt = edge["to"]
            if nxt not in shortest_to:
                shortest_to[nxt] = (seed_scen, path + [edge])
                q.append(nxt)

    # Enforce 100% reachability of ALL declared states.
    unreachable_states = sorted(set(states.keys()) - set(shortest_to.keys()))
    for ust in unreachable_states:
        errors.append(f"Screen '{sid}' state '{ust}' is unreachable from any launchable scenario.")

    sequences: list[dict] = []
    covered_edges: set[str] = set()
    for tr in valid_transitions:
        tid = tr["id"]
        if tr["from"] not in shortest_to:
            errors.append(f"Screen '{sid}' transition '{tid}' is unreachable from any launchable scenario.")
            continue
        seed_scen, prefix = shortest_to[tr["from"]]
        steps = [f"launch --biocoach-scenario {seed_scen}"]
        steps.extend(e["action"] for e in prefix)
        steps.append(tr["action"])
        sequences.append({
            "scenario": seed_scen,
            "steps": steps,
            "endState": tr["to"],
            "transitionId": tid,
        })
        covered_edges.add(tid)

    checklist_lines.append(f"## Screen: `{sid}` ({screen['name']})")
    checklist_lines.append("")
    checklist_lines.append("### Reachable states (launch scenarios and derived states)")
    for st in screen.get("states", []):
        scen_tag = f"`--biocoach-scenario {st['scenario']}`" if st.get("scenario") else "derived via action"
        checklist_lines.append(f"- [ ] State `{st['id']}` ({scen_tag}): {st['expectation']}")
    checklist_lines.append("")
    checklist_lines.append("### Action sequences (globally shortest paths, 100% edge coverage)")
    for seq in sequences:
        chain = " -> ".join(seq["steps"])
        checklist_lines.append(f"- [ ] `{seq['transitionId']}`: `{chain}` => verify state `{seq['endState']}`")
    checklist_lines.append("")

    summary_screens.append({
        "id": sid,
        "states": len(states),
        "reachableStates": len(shortest_to),
        "transitions": len(transitions),
        "coveredTransitions": len(covered_edges),
        "sequences": sequences,
    })

# Bidirectional drift check against ACTUAL `.accessibilityIdentifier(...)` bindings.
undocumented_ids = sorted(bound_ids - declared_ids)
stale_ids = sorted(declared_ids - bound_ids)
if undocumented_ids:
    errors.append("Bound UI AccessibilityIDs missing from specs/feature-map.json: " + ", ".join(undocumented_ids))
if stale_ids:
    errors.append("Stale AccessibilityIDs in specs/feature-map.json not bound in SwiftUI views: " + ", ".join(stale_ids))

unused_scenarios = sorted(code_scenarios - declared_scenarios)
if unused_scenarios:
    errors.append("AppLaunchScenario cases missing from specs/feature-map.json: " + ", ".join(unused_scenarios))

report = {
    "screens": summary_screens,
    "accessibilityIDsVerified": len(bound_ids),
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
total_reachable = sum(s["reachableStates"] for s in summary_screens)
total_edges = sum(s["transitions"] for s in summary_screens)
total_covered = sum(s["coveredTransitions"] for s in summary_screens)
print(
    f"Feature map verified ({len(summary_screens)} screen(s), {total_reachable}/{total_states} states reachable, "
    f"{total_covered}/{total_edges} transitions covered, {len(bound_ids)} bound AccessibilityIDs synced)."
)
PY
