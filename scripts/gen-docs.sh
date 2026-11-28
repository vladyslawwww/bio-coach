#!/usr/bin/env bash
# Deterministically generates docs/architecture/generated-map.md from monorepo.json,
# Swift source files, specs/formal/BioCoachSafety.tla/.cfg, and .agents/skills/.
# Output contains zero timestamps and sorts all traversal inputs so identical trees
# produce byte-identical docs across filesystems.
#
# Usage:
#   ./scripts/gen-docs.sh          (regenerate docs/architecture/generated-map.md)
#   ./scripts/gen-docs.sh --check  (fail if committed diagram doc is out of date)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

mode="write"
if [[ "${1:-}" == "--check" ]]; then
    mode="check"
fi

python3 - "$REPO_ROOT" "$mode" <<'PY'
from __future__ import annotations
from collections import defaultdict
import difflib
import json
import os
import re
import sys

repo_root = sys.argv[1]
mode = sys.argv[2]
out_path = os.path.join(repo_root, "docs", "architecture", "generated-map.md")

with open(os.path.join(repo_root, "monorepo.json"), "r", encoding="utf-8") as fh:
    manifest = json.load(fh)

layers = sorted(manifest["layers"], key=lambda x: x["rank"])
modules: dict[str, dict] = manifest["modules"]

PUBLIC_TYPE_RE = re.compile(
    r"^\s*public\s+(?:final\s+)?(?:indirect\s+)?"
    r"(struct|enum|class|actor|protocol)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
PUBLIC_FUNC_RE = re.compile(
    r"^\s*public\s+(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("
)
APP_ENTRY_RE = re.compile(
    r"^\s*(?:public\s+|internal\s+)?(?:final\s+)?struct\s+([A-Za-z_][A-Za-z0-9_]*)\s*:\s*App\b"
)

module_symbols: dict[str, list[dict]] = defaultdict(list)
for mod_name, cfg in sorted(modules.items()):
    src_dir = os.path.join(repo_root, cfg["path"], "Sources")
    if not os.path.isdir(src_dir):
        continue
    is_app = cfg.get("kind") == "app"
    for root, dirs, files in os.walk(src_dir):
        dirs.sort()
        for fname in sorted(files):
            if not fname.endswith(".swift"):
                continue
            abs_file = os.path.join(root, fname)
            rel_file = os.path.relpath(abs_file, repo_root)
            with open(abs_file, "r", encoding="utf-8") as fh:
                lines = fh.readlines()
            depth = 0
            for idx, line in enumerate(lines, start=1):
                if depth == 0:
                    m_type = PUBLIC_TYPE_RE.match(line)
                    if m_type:
                        module_symbols[mod_name].append({
                            "kind": m_type.group(1),
                            "name": m_type.group(2),
                            "file": rel_file,
                            "line": idx,
                        })
                    elif is_app:
                        m_app = APP_ENTRY_RE.match(line)
                        if m_app:
                            module_symbols[mod_name].append({
                                "kind": "App",
                                "name": m_app.group(1),
                                "file": rel_file,
                                "line": idx,
                            })
                    m_fn = PUBLIC_FUNC_RE.match(line)
                    if m_fn:
                        module_symbols[mod_name].append({
                            "kind": "func",
                            "name": m_fn.group(1),
                            "file": rel_file,
                            "line": idx,
                        })
                depth = max(0, depth + line.count("{") - line.count("}"))

for mod_name in module_symbols:
    module_symbols[mod_name].sort(key=lambda s: (s["name"], s["kind"], s["file"], s["line"]))

# Parse formal safety invariants from specs/formal/BioCoachSafety.cfg
# AND parse state transitions directly from specs/formal/BioCoachSafety.tla so TLA+ drift fails --check.
invariants: list[str] = []
cfg_path = os.path.join(repo_root, "specs", "formal", "BioCoachSafety.cfg")
if os.path.isfile(cfg_path):
    in_inv = False
    with open(cfg_path, "r", encoding="utf-8") as fh:
        for raw in fh:
            s = raw.strip()
            if s == "INVARIANTS":
                in_inv = True
                continue
            if in_inv:
                if not s or s.isupper():
                    break
                invariants.append(s)

tla_init_state = "idle"
tla_transitions: list[tuple[str, str, str]] = []
tla_path = os.path.join(repo_root, "specs", "formal", "BioCoachSafety.tla")
if os.path.isfile(tla_path):
    with open(tla_path, "r", encoding="utf-8") as fh:
        tla_src = fh.read()
    m_init = re.search(r'sessionState\s*=\s*"([a-zA-Z0-9_]+)"', tla_src)
    if m_init:
        tla_init_state = m_init.group(1)
    action_blocks = re.split(r"\n(?=[A-Za-z][A-Za-z0-9_]*\s*==)", tla_src)
    for block in action_blocks:
        m_head = re.match(r"^([A-Za-z][A-Za-z0-9_]*)\s*==", block.strip())
        if not m_head:
            continue
        action_name = m_head.group(1)
        m_next = re.search(r"sessionState'\s*=\s*\"([a-zA-Z0-9_]+)\"", block)
        if not m_next:
            continue
        to_state = m_next.group(1)
        m_from_single = re.search(r'sessionState\s*=\s*"([a-zA-Z0-9_]+)"', block)
        m_from_set = re.search(r'sessionState\s*\\in\s*\{([^}]+)\}', block)
        if m_from_set:
            for src in re.findall(r'"([a-zA-Z0-9_]+)"', m_from_set.group(1)):
                tla_transitions.append((src, to_state, action_name))
        elif m_from_single:
            tla_transitions.append((m_from_single.group(1), to_state, action_name))

# Parse canonical skills catalog from .agents/skills/*/SKILL.md.
skills: list[tuple[str, str]] = []
skills_root = os.path.join(repo_root, ".agents", "skills")
if os.path.isdir(skills_root):
    for entry in sorted(os.listdir(skills_root)):
        sfile = os.path.join(skills_root, entry, "SKILL.md")
        if not os.path.isfile(sfile):
            continue
        desc = ""
        with open(sfile, "r", encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("description:"):
                    desc = line.split(":", 1)[1].strip().strip('"').strip("'")
                    break
        skills.append((entry, desc))

def symbol_summary(mod: str, limit: int = 4) -> str:
    names = [s["name"] for s in module_symbols.get(mod, [])]
    if not names:
        return "none"
    if len(names) <= limit:
        return ", ".join(names)
    return ", ".join(names[:limit]) + f" (+{len(names) - limit} more)"

lines: list[str] = [
    "<!-- GENERATED FILE: DO NOT EDIT MANUALLY. Run `./scripts/gen-docs.sh` to update. -->",
    "",
    "# Technical architecture and app logic map",
    "",
    "This file is generated deterministically from `monorepo.json`, Swift `Sources/`, `specs/formal/BioCoachSafety.tla`, `specs/formal/BioCoachSafety.cfg`, and `.agents/skills/`. Pre-commit hooks and CI reject any drift.",
    "",
    "## 1. Monorepo module dependency DAG",
    "",
    "```mermaid",
    "flowchart TD",
]

for layer in layers:
    lname = layer["name"]
    layer_mods = [m for m, c in sorted(modules.items()) if c["layer"] == lname]
    if not layer_mods:
        continue
    sg_id = f"layer_{layer['rank']}_{lname.replace('-', '_')}"
    lines.append(f'    subgraph {sg_id}["Layer {layer["rank"]}: {lname}"]')
    for mod in layer_mods:
        count = len(module_symbols.get(mod, []))
        unit = "symbol" if count == 1 else "symbols"
        lines.append(f'        {mod}["{mod} ({count} {unit})"]')
    lines.append("    end")

for mod_name, cfg in sorted(modules.items()):
    for dep in sorted(cfg.get("allowedInternalDeps", [])):
        lines.append(f"    {mod_name} --> {dep}")

lines.extend([
    "```",
    "",
    "## 2. Core data flow (implemented contracts and planned surfaces)",
    "",
    "Solid arrows show implemented package contracts from `monorepo.json`; dashed arrows mark planned external platform integrations.",
    "",
    "```mermaid",
    "flowchart LR",
    '    subgraph planned_inputs["Planned platform inputs"]',
    '        HK["Apple HealthKit + Fitatu nutrition (planned adapter)"]',
    '        WatchIn["Apple Watch set logging (planned)"]',
    '        Manual["ADHD 2-tap capture (planned)"]',
    "    end",
    "",
    '    subgraph core["Implemented Swift 6 packages"]',
    f'        Sync["BioCoachSync: {symbol_summary("BioCoachSync")}"]',
    f'        Persist["BioCoachPersistence: {symbol_summary("BioCoachPersistence")}"]',
    f'        Domain["BioCoachDomain: {symbol_summary("BioCoachDomain")}"]',
    f'        Analytics["BioCoachAnalytics: {symbol_summary("BioCoachAnalytics")}"]',
    f'        Coach["BioCoachCoach: {symbol_summary("BioCoachCoach")}"]',
    "    end",
    "",
    '    subgraph surfaces["Native app targets (scaffolded)"]',
    f'        IOS["BioCoachIOS: {symbol_summary("BioCoachIOS")}"]',
    f'        WatchApp["BioCoachWatch: {symbol_summary("BioCoachWatch")}"]',
    f'        MacBridge["BioCoachMacBridge: {symbol_summary("BioCoachMacBridge")}"]',
    "    end",
    "",
    "    HK -.-> Sync",
    "    WatchIn -.-> Sync",
    "    Manual -.-> Persist",
    "    Sync --> Domain",
    "    Persist --> Domain",
    "    Analytics --> Domain",
    "    Coach --> Domain",
    "    Coach --> Analytics",
    "    IOS --> Analytics",
    "    IOS --> Domain",
    "    WatchApp --> Domain",
    "    MacBridge --> Coach",
    "```",
    "",
    "## 3. Formal safety state machine (`specs/formal/BioCoachSafety.tla`)",
    "",
    "Transitions below are parsed directly from `specs/formal/BioCoachSafety.tla`.",
    "",
    "```mermaid",
    "stateDiagram-v2",
    f"    [*] --> {tla_init_state}",
])

for src, dst, action in tla_transitions:
    lines.append(f"    {src} --> {dst}: {action}")

lines.extend([
    "```",
    "",
    "**Verified formal invariants:** " + (", ".join(f"`{inv}`" for inv in invariants) if invariants else "none"),
    "",
    "## 4. Live module public API and app entrypoint inventory",
    "",
    "| Module | Layer | Internal deps | Public API / App Entrypoint |",
    "| --- | --- | --- | --- |",
])

for mod_name, cfg in sorted(modules.items()):
    deps = ", ".join(cfg.get("allowedInternalDeps", [])) or "none"
    syms = ", ".join(f"`{s['name']}`" for s in module_symbols.get(mod_name, [])) or "none"
    lines.append(f"| `{mod_name}` | `{cfg['layer']}` | {deps} | {syms} |")

lines.extend([
    "",
    "## 5. Canonical agent skills (`.agents/skills/`)",
    "",
    "| Skill | Purpose |",
    "| --- | --- |",
])

for sname, sdesc in skills:
    lines.append(f"| `{sname}` | {sdesc} |")

rendered = "\n".join(lines) + "\n"

if mode == "check":
    if not os.path.isfile(out_path):
        sys.stderr.write(
            "DOCS-DRIFT ERROR: Missing docs/architecture/generated-map.md. Run ./scripts/gen-docs.sh.\n"
        )
        sys.exit(1)
    with open(out_path, "r", encoding="utf-8") as fh:
        existing = fh.read()
    if existing != rendered:
        diff = "".join(
            difflib.unified_diff(
                existing.splitlines(keepends=True),
                rendered.splitlines(keepends=True),
                fromfile="docs/architecture/generated-map.md (committed)",
                tofile="docs/architecture/generated-map.md (expected)",
            )
        )
        sys.stderr.write(
            "DOCS-DRIFT ERROR: docs/architecture/generated-map.md is out of date. "
            "Run `./scripts/gen-docs.sh` and commit the updated file.\n"
        )
        sys.stderr.write(diff[:2000] + "\n")
        sys.exit(1)
    print("Generated architecture map is up to date (0 drift).")
else:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write(rendered)
    print(f"Generated {os.path.relpath(out_path, repo_root)} ({len(modules)} modules, {len(skills)} skills).")
PY
