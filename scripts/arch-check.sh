#!/usr/bin/env bash
# Custom deterministic monorepo architecture, cycle-detection, and anti-shortcut linter.
# Enforces monorepo.json boundaries, DFS acyclic dependency graph, purity, and test presence.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

python3 - "$REPO_ROOT" <<'PY'
from __future__ import annotations
import json
import os
import re
import subprocess
import sys

repo_root = sys.argv[1]
manifest_path = os.path.join(repo_root, "monorepo.json")
errors: list[str] = []

def fail(msg: str) -> None:
    errors.append(msg)

# 1. Never track generated .xcodeproj bundles in git.
tracked = subprocess.check_output(["git", "ls-files"], cwd=repo_root, text=True).splitlines()
for f in tracked:
    if re.search(r"\.xcodeproj(/|$)", f):
        fail(f"Tracked .xcodeproj file found in git: {f}. Edit project.yml and run ./scripts/gen-xcode.sh.")

# 2. Load monorepo.json manifest and verify every directory under Packages/ and Apps/ is declared.
if not os.path.isfile(manifest_path):
    fail("Missing monorepo.json manifest at repository root.")
    sys.stderr.write("\n".join(f"ARCH ERROR: {e}" for e in errors) + "\n")
    sys.exit(1)

with open(manifest_path, "r", encoding="utf-8") as fh:
    manifest = json.load(fh)

layer_rank = {layer["name"]: layer["rank"] for layer in manifest.get("layers", [])}
modules: dict[str, dict] = manifest.get("modules", {})

declared_paths = {m["path"] for m in modules.values()}
for root_dir in ("Packages", "Apps"):
    abs_root = os.path.join(repo_root, root_dir)
    if not os.path.isdir(abs_root):
        continue
    for entry in sorted(os.listdir(abs_root)):
        rel = f"{root_dir}/{entry}"
        if os.path.isdir(os.path.join(repo_root, rel)) and rel not in declared_paths:
            fail(f"Undeclared monorepo module directory '{rel}'. Register it in monorepo.json.")

# 3. Verify layer rank monotonicity and ZERO circular dependencies (DFS 3-color cycle detector).
graph: dict[str, list[str]] = {}
for name, cfg in modules.items():
    deps = cfg.get("allowedInternalDeps", [])
    graph[name] = deps
    my_rank = layer_rank.get(cfg.get("layer", ""), -1)
    if my_rank < 0:
        fail(f"Module '{name}' references unknown layer '{cfg.get('layer')}'.")
    for dep in deps:
        if dep not in modules:
            fail(f"Module '{name}' declares unknown internal dependency '{dep}'.")
            continue
        dep_rank = layer_rank.get(modules[dep].get("layer", ""), -1)
        if dep_rank >= my_rank and not (cfg.get("layer") == "engine" and modules[dep].get("layer") == "domain"):
            if dep_rank > my_rank:
                fail(
                    f"Layer violation: '{name}' (layer {cfg['layer']}, rank {my_rank}) "
                    f"cannot depend on higher-rank '{dep}' (layer {modules[dep]['layer']}, rank {dep_rank})."
                )
            elif dep_rank == my_rank:
                fail(
                    f"Same-layer coupling violation: '{name}' cannot depend on sibling '{dep}' "
                    f"in layer '{cfg['layer']}'. Extract shared types to a lower layer."
                )

WHITE, GRAY, BLACK = 0, 1, 2
color = {node: WHITE for node in graph}
stack: list[str] = []

def dfs(node: str) -> None:
    color[node] = GRAY
    stack.append(node)
    for nxt in graph.get(node, []):
        if nxt not in color:
            continue
        if color[nxt] == GRAY:
            cycle_start = stack.index(nxt)
            cycle = " -> ".join(stack[cycle_start:] + [nxt])
            fail(f"Circular module dependency detected in monorepo.json: {cycle}")
        elif color[nxt] == WHITE:
            dfs(nxt)
    stack.pop()
    color[node] = BLACK

for node in sorted(graph):
    if color[node] == WHITE:
        dfs(node)

# 4. Scan actual Swift imports across every module's Sources/ and verify against monorepo.json + cycle check.
IMPORT_RE = re.compile(r"^\s*(?:public\s+|internal\s+|private\s+|@testable\s+)?import\s+([A-Za-z0-9_]+)")
actual_edges: dict[str, set[str]] = {name: set() for name in modules}

for name, cfg in modules.items():
    src_dir = os.path.join(repo_root, cfg["path"], "Sources")
    allowed = set(cfg.get("allowedInternalDeps", [])) | set(cfg.get("allowedExternalImports", []))
    if not os.path.isdir(src_dir):
        fail(f"Module '{name}' is missing Sources/ directory at {cfg['path']}/Sources.")
        continue

    for root, _, files in os.walk(src_dir):
        for fname in sorted(files):
            if not fname.endswith(".swift"):
                continue
            fpath = os.path.join(root, fname)
            rel_file = os.path.relpath(fpath, repo_root)
            with open(fpath, "r", encoding="utf-8") as fh:
                content = fh.read()

            for lineno, line in enumerate(content.splitlines(), start=1):
                match = IMPORT_RE.match(line)
                if match:
                    imported = match.group(1)
                    if imported in modules:
                        actual_edges[name].add(imported)
                        if imported == name:
                            fail(f"{rel_file}:{lineno}: module '{name}' cannot self-import.")
                    if imported not in allowed:
                        fail(
                            f"{rel_file}:{lineno}: '{name}' cannot import '{imported}' "
                            f"(allowed: {', '.join(sorted(allowed))})"
                        )

            if cfg.get("deterministicSourcesOnly"):
                if re.search(r"\b(Date\(\)|UUID\(\))", content):
                    fail(
                        f"{rel_file}: '{name}' must stay deterministic "
                        "(pass explicit dates/IDs instead of calling Date() or UUID())."
                    )

    if cfg.get("requiresUnitTests"):
        tests_dir = os.path.join(repo_root, cfg["path"], "Tests")
        test_files = []
        if os.path.isdir(tests_dir):
            for r, _, fs in os.walk(tests_dir):
                test_files.extend(f for f in fs if f.endswith("Tests.swift"))
        if not test_files:
            fail(f"Module '{name}' is missing unit tests under {cfg['path']}/Tests/*Tests.swift.")

# 5. Also run DFS cycle detection on actual observed Swift imports (belt-and-suspenders).
obs_color = {node: WHITE for node in actual_edges}
obs_stack: list[str] = []

def obs_dfs(node: str) -> None:
    obs_color[node] = GRAY
    obs_stack.append(node)
    for nxt in sorted(actual_edges.get(node, set())):
        if obs_color[nxt] == GRAY:
            idx = obs_stack.index(nxt)
            fail("Circular Swift import graph detected: " + " -> ".join(obs_stack[idx:] + [nxt]))
        elif obs_color[nxt] == WHITE:
            obs_dfs(nxt)
    obs_stack.pop()
    obs_color[node] = BLACK

for node in sorted(actual_edges):
    if obs_color[node] == WHITE:
        obs_dfs(node)

# 6. Enforce ADR-0012 iOS boundaries (no retired pre-ADR-0012 root views or MacBridge runtimes in BioCoachIOS).
RETIRED_IOS_VIEWS = {
    "TrainingView.swift",
    "DailyCoachView.swift",
    "CalendarPlanView.swift",
    "BYOKView.swift",
}
RETIRED_IOS_VIEW_DECL_RE = re.compile(
    r"\b(?:struct|class|actor|enum|typealias)\s+(TrainingView|DailyCoachView|CalendarPlanView|BYOKView)\b"
)
NON_BYOK_IOS_RE = re.compile(r"\b(MacBridgeCoach|MacBridgeService|MacBridgePairing)\b")

def strip_swift_comments(source: str) -> str:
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

ios_cfg = modules.get("BioCoachIOS")
if ios_cfg:
    ios_src_dir = os.path.join(repo_root, ios_cfg["path"], "Sources")
    if os.path.isdir(ios_src_dir):
        for root, _, files in os.walk(ios_src_dir):
            for fname in sorted(files):
                if not fname.endswith(".swift"):
                    continue
                fpath = os.path.join(root, fname)
                rel_file = os.path.relpath(fpath, repo_root)
                if fname in RETIRED_IOS_VIEWS:
                    fail(
                        f"{rel_file}: retired pre-ADR-0012 view '{fname}' cannot be reintroduced in BioCoachIOS "
                        "(use FitNotes/BYOK surfaces and keep specs/feature-map.json in sync)."
                    )
                with open(fpath, "r", encoding="utf-8") as fh:
                    cleaned = strip_swift_comments(fh.read())
                for lineno, line in enumerate(cleaned.splitlines(), start=1):
                    m_decl = RETIRED_IOS_VIEW_DECL_RE.search(line)
                    if m_decl:
                        fail(
                            f"{rel_file}:{lineno}: retired pre-ADR-0012 view type '{m_decl.group(1)}' "
                            "cannot be reintroduced in BioCoachIOS (use FitNotes/BYOK surfaces and sync specs/feature-map.json)."
                        )
                    m = NON_BYOK_IOS_RE.search(line)
                    if m:
                        fail(
                            f"{rel_file}:{lineno}: BioCoachIOS cannot reference non-BYOK runtime '{m.group(1)}' "
                            "(ADR-0012 requires BYOK-only AI runtime in iOS)."
                        )

if errors:
    for err in errors:
        sys.stderr.write(f"ARCH ERROR: {err}\n")
    sys.stderr.write(f"Architecture check failed with {len(errors)} violation(s).\n")
    sys.exit(1)

print(f"Architecture and monorepo DAG verified ({len(modules)} modules, 0 cycles, 0 violations).")
PY
