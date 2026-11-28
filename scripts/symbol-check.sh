#!/usr/bin/env bash
# Deterministic Symbol Registry & Anti-Reimplementation Gate (Layer 1).
# Prevents agents from reinventing existing types, protocols, helpers, or functions across the monorepo.
#
# Usage:
#   ./scripts/symbol-check.sh          (enforce zero duplicate type names or identical function clones)
#   ./scripts/symbol-check.sh --list   (print canonical symbol catalog before creating any new code)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/.build/reports"

mode="${1:---check}"

python3 - "$REPO_ROOT" "$mode" <<'PY'
from __future__ import annotations
from collections import defaultdict
import hashlib
import json
import os
import re
import sys

repo_root = sys.argv[1]
mode = sys.argv[2]

with open(os.path.join(repo_root, "monorepo.json"), "r", encoding="utf-8") as fh:
    manifest = json.load(fh)

TYPE_DECL_RE = re.compile(
    r"^\s*(?:public\s+|internal\s+|package\s+|fileprivate\s+|private\s+)?(?:final\s+)?(?:indirect\s+)?"
    r"(struct|enum|class|actor|protocol)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
TOP_FUNC_RE = re.compile(
    r"^(?:public\s+|internal\s+|package\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)"
)
ANY_FUNC_RE = re.compile(
    r"^\s*(?:public\s+|internal\s+|package\s+|private\s+|fileprivate\s+)?(?:static\s+|class\s+)?"
    r"func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("
)

# Standard SwiftUI / Swift App entry names allowed once per app target.
PER_APP_ALLOWED_TYPES = {"ContentView", "AccessibilityID"}

type_registry: dict[str, list[dict]] = defaultdict(list)
top_func_registry: dict[str, list[dict]] = defaultdict(list)
func_body_hashes: dict[str, list[dict]] = defaultdict(list)
catalog: list[dict] = []

def normalize_body(lines: list[str]) -> str:
    cleaned = []
    for raw in lines:
        s = raw.split("//", 1)[0].strip()
        if not s:
            continue
        # Normalize whitespace so formatting tweaks cannot hide copy-paste clones.
        s = re.sub(r"\s+", " ", s)
        cleaned.append(s)
    return "\n".join(cleaned)

for mod_name, cfg in sorted(manifest["modules"].items()):
    src_dir = os.path.join(repo_root, cfg["path"], "Sources")
    if not os.path.isdir(src_dir):
        continue
    for root, _, files in os.walk(src_dir):
        for fname in sorted(files):
            if not fname.endswith(".swift"):
                continue
            abs_path = os.path.join(root, fname)
            rel_path = os.path.relpath(abs_path, repo_root)
            with open(abs_path, "r", encoding="utf-8") as fh:
                lines = fh.readlines()

            brace_depth = 0
            idx = 0
            while idx < len(lines):
                line = lines[idx]
                m_type = TYPE_DECL_RE.match(line)
                if m_type and brace_depth == 0:
                    kind, sym = m_type.group(1), m_type.group(2)
                    entry = {"module": mod_name, "kind": kind, "name": sym, "file": rel_path, "line": idx + 1}
                    type_registry[sym].append(entry)
                    catalog.append(entry)

                m_top_func = TOP_FUNC_RE.match(line)
                if m_top_func and brace_depth == 0:
                    fname_sym = m_top_func.group(1)
                    sig = f"{fname_sym}({m_top_func.group(2).strip()})"
                    entry = {"module": mod_name, "kind": "func", "name": fname_sym, "signature": sig, "file": rel_path, "line": idx + 1}
                    top_func_registry[fname_sym].append(entry)
                    catalog.append(entry)

                m_any_func = ANY_FUNC_RE.match(line)
                if m_any_func:
                    fn_name = m_any_func.group(1)
                    # Capture function body via brace tracking to detect structural clones.
                    fn_lines = []
                    sub_depth = 0
                    started = False
                    scan = idx
                    while scan < len(lines):
                        l = lines[scan]
                        opens = l.count("{")
                        closes = l.count("}")
                        if opens > 0:
                            started = True
                        if started:
                            fn_lines.append(l)
                        sub_depth += opens - closes
                        if started and sub_depth <= 0:
                            break
                        scan += 1
                    # Only hash non-trivial functions (>= 6 non-empty lines) to avoid flagging trivial 1-line getters.
                    norm = normalize_body(fn_lines[1:-1] if len(fn_lines) > 2 else fn_lines)
                    non_empty_count = len([x for x in norm.splitlines() if x])
                    if non_empty_count >= 6:
                        digest = hashlib.sha256(norm.encode("utf-8")).hexdigest()[:16]
                        func_body_hashes[digest].append({
                            "module": mod_name,
                            "func": fn_name,
                            "file": rel_path,
                            "line": idx + 1,
                            "lines": non_empty_count,
                        })

                brace_depth = max(0, brace_depth + line.count("{") - line.count("}"))
                idx += 1

report_path = os.path.join(repo_root, ".build", "reports", "symbol-index.json")
with open(report_path, "w", encoding="utf-8") as fh:
    json.dump({"symbols": catalog}, fh, indent=2)

if mode == "--list":
    print("# Canonical Bio-Coach Symbol Index (search before creating new types or helpers)")
    for entry in sorted(catalog, key=lambda x: (x["module"], x["kind"], x["name"])):
        print(f"- [{entry['module']}] {entry['kind']} {entry['name']} ({entry['file']}:{entry['line']})")
    sys.exit(0)

errors: list[str] = []

# 1. Zero duplicate top-level type declarations across the monorepo.
for sym, entries in sorted(type_registry.items()):
    if len(entries) <= 1:
        continue
    if sym in PER_APP_ALLOWED_TYPES:
        app_mods = [e["module"] for e in entries]
        if len(set(app_mods)) == len(entries) and all(manifest["modules"][m]["kind"] == "app" for m in app_mods):
            continue
    locs = ", ".join(f"{e['file']}:{e['line']}" for e in entries)
    errors.append(
        f"Duplicate type '{sym}' declared in multiple places ({locs}). Reuse the canonical type instead of re-implementing it."
    )

# 2. Zero duplicate top-level helper function names across packages.
for fn_name, entries in sorted(top_func_registry.items()):
    if len(entries) > 1:
        locs = ", ".join(f"{e['file']}:{e['line']}" for e in entries)
        errors.append(
            f"Duplicate top-level helper function '{fn_name}' ({locs}). Consolidate into one canonical helper."
        )

# 3. Zero identical non-trivial function body clones (even when renamed).
for digest, entries in sorted(func_body_hashes.items()):
    if len(entries) > 1:
        locs = ", ".join(f"{e['func']}@{e['file']}:{e['line']}" for e in entries)
        errors.append(
            f"Duplicate function implementation detected (hash {digest}): {locs}. Extract a shared helper in the lowest shared layer."
        )

if errors:
    for err in errors:
        sys.stderr.write(f"SYMBOL ERROR: {err}\n")
    sys.stderr.write(f"Symbol & anti-reimplementation check failed with {len(errors)} violation(s).\n")
    sys.exit(1)

print(f"Symbol uniqueness verified ({len(catalog)} canonical symbols, 0 duplicate types, 0 function clones).")
PY
