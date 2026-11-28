#!/usr/bin/env bash
# Deterministically generates docs/architecture/generated-map.md from monorepo.json,
# Swift source files, specs/formal/BioCoachSafety.tla, and .agents/skills/.
# Output contains zero timestamps so identical source trees produce byte-identical docs.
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

TYPE_RE = re.compile(
    r"^\s*(?:public\s+|internal\s+|package\s+)?(?:final\s+)?(?:indirect\s+)?"
    r"(struct|enum|class|actor|protocol)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
PUBLIC_FUNC_RE = re.compile(
    r"^\s*public\s+(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("
)

module_symbols: dict[str, list[dict]] = defaultdict(list)
for mod_name, cfg in sorted(modules.items()):
    src_dir = os.path.join(repo_root, cfg["path"], "Sources")
    if not os.path.isdir(src_dir):
        continue
    for root, _, files in os.walk(src_dir):
        for fname in sorted(files):
            if not fname.endswith(".swift"):
                continue
            abs_file = os.path.join(root, fname)
            rel_file = os.path.relpath(abs_file, repo_root)
            with open(abs_file, "r", encoding="utf-8") as fh:
                lines = fh.readlines()
            depth = 0
            for idx, line in enumerate(lines, start=1):
                m_type = TYPE_RE.match(line)
                if m_type and depth == 0:
                    module_symbols[mod_name].append({
                        "kind": m_type.group(1),
                        "name": m_type.group(2),
                        "file": rel_file,
                        "line": idx,
                    })
                m_fn = PUBLIC_FUNC_RE.match(line)
                if m_fn and depth == 0:
                    module_symbols[mod_name].append({
                        "kind": "func",
                        "name": m_fn.group(1),
                        "file": rel_file,
                        "line": idx,
                    })
                depth = max(0, depth + line.count("{") - line.count("}"))

# Parse formal safety invariants from specs/formal/BioCoachSafety.cfg.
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
    "This file is generated deterministically from `monorepo.json`, Swift `Sources/`, `specs/formal/BioCoachSafety.cfg`, and `.agents/skills/`. Pre-commit hooks and CI reject any drift.",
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
    "## 2. End-to-end app logic and data flow",
    "",
    "```mermaid",
    "flowchart LR",
    '    subgraph inputs["External and user inputs"]',
    '        HK["Apple HealthKit (steps, sleep, HR, HRV)"]',
    '        Fitatu["Fitatu (calories and macros via HealthKit or import)"]',
    '        WatchIn["Apple Watch sets (RIR, MMC, tension)"]',
    '        Manual["ADHD 2-tap capture (mood, MVS, gym fee)"]',
    "    end",
    "",
    '    subgraph core["Pure Swift 6 local-first core"]',
    f'        Sync["BioCoachSync: {symbol_summary("BioCoachSync")}"]',
    f'        Persist["BioCoachPersistence: {symbol_summary("BioCoachPersistence")}"]',
    f'        Domain["BioCoachDomain: {symbol_summary("BioCoachDomain")}"]',
    f'        Analytics["BioCoachAnalytics: {symbol_summary("BioCoachAnalytics")}"]',
    f'        Coach["BioCoachCoach: {symbol_summary("BioCoachCoach")}"]',
    "    end",
    "",
    '    subgraph surfaces["Apple ecosystem surfaces"]',
    '        IOS["BioCoachIOS (iPhone dashboard, Live Activities, widgets)"]',
    '        WatchApp["BioCoachWatch (wrist set logger)"]',
    '        MacBridge["BioCoachMacBridge (BYO CLI subscriptions over LAN or Tailscale)"]',
    "    end",
    "",
    "    HK --> Sync",
    "    Fitatu --> Sync",
    "    WatchIn --> Sync",
    "    Manual --> Persist",
    "    Sync --> Domain",
    "    Sync --> Persist",
    "    Persist --> Analytics",
    "    Domain --> Analytics",
    "    Analytics --> Coach",
    "    Analytics --> IOS",
    "    Coach --> IOS",
    "    Coach --> MacBridge",
    "    Sync --> WatchApp",
    "```",
    "",
    "## 3. Formal safety state machine (`specs/formal/BioCoachSafety.tla`)",
    "",
    "Every workout session supports a reverse state (edit or delete back to `idle`), and every outbound coaching payload passes through `PrivacyRedactor` before leaving the device.",
    "",
    "```mermaid",
    "stateDiagram-v2",
    "    [*] --> idle",
    "    idle --> active: StartSession",
    "    active --> saved: SaveSession",
    "    active --> idle: EditOrDeleteSession",
    "    saved --> idle: EditOrDeleteSession",
    "```",
    "",
    "**Verified formal invariants:** " + (", ".join(f"`{inv}`" for inv in invariants) if invariants else "none"),
    "",
    "## 4. Live module and public symbol inventory",
    "",
    "| Module | Layer | Internal deps | Symbols |",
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
