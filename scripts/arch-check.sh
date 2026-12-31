#!/usr/bin/env bash
# Checks the module boundaries declared in monorepo.json: layers, cycles, imports, purity and tests.
#   ./scripts/arch-check.sh            check the repository
#   ./scripts/arch-check.sh --verify   prove the check catches each kind of mistake
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
cd "$REPO_ROOT"

python3 - "${1:-}" <<'PY'
from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

NOISE = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*[\s\S]*?\*/')
IMPORT = re.compile(
    r"^[ \t]*(?:@\w+(?:\([^)]*\))?[ \t]+)*(?:(?:public|package|internal|fileprivate|private)[ \t]+)?"
    r"import[ \t]+(?:(?:typealias|struct|class|enum|protocol|let|var|func)[ \t]+)?(\w+)",
    re.MULTILINE,
)
IMPURE = re.compile(r"\b(?:Date|UUID)\(\)")


def code_only(text: str) -> str:
    """Blanks comments and strings, keeping line numbers."""
    return NOISE.sub(lambda match: "\n" * match.group().count("\n"), text)


def find_cycle(graph: dict[str, set[str]]) -> list[str] | None:
    done: set[str] = set()

    def visit(node: str, path: list[str]) -> list[str] | None:
        if node in path:
            return path[path.index(node) :] + [node]
        if node in done:
            return None
        for following in sorted(graph.get(node, ())):
            if cycle := visit(following, path + [node]):
                return cycle
        done.add(node)
        return None

    return next((cycle for node in sorted(graph) if (cycle := visit(node, []))), None)


def check(root: Path) -> list[str]:
    manifest = json.loads((root / "monorepo.json").read_text())
    rank = {layer["name"]: layer["rank"] for layer in manifest["layers"]}
    modules = manifest["modules"]
    errors: list[str] = []

    declared = {module["path"] for module in modules.values()}
    for folder in sorted(path for top in ("Packages", "Apps") for path in (root / top).glob("*") if path.is_dir()):
        if (relative := folder.relative_to(root).as_posix()) not in declared:
            errors.append(f"{relative} is not declared in monorepo.json.")

    allowed_graph = {name: set(module["allowedInternalDeps"]) for name, module in modules.items()}
    for name, dependencies in allowed_graph.items():
        for dependency in sorted(dependencies):
            if dependency not in modules:
                errors.append(f"{name} declares unknown dependency {dependency}.")
            elif rank[modules[dependency]["layer"]] >= rank[modules[name]["layer"]]:
                errors.append(f"{name} cannot depend on {dependency}: it is not in a lower layer.")
    if cycle := find_cycle(allowed_graph):
        errors.append("Circular dependency in monorepo.json: " + " -> ".join(cycle))

    for name, module in modules.items():
        folder = root / module["path"]
        tests = [path for path in (folder / "Tests").rglob("*.swift")]
        sources = [path for path in folder.rglob("*.swift") if folder / "Tests" not in path.parents]
        if not sources:
            errors.append(f"{name} has no Swift sources in {module['path']}.")
        if module["requiresUnitTests"] and not any(path.name.endswith("Tests.swift") for path in tests):
            errors.append(f"{name} has no unit tests in {module['path']}/Tests.")
        allowed = allowed_graph[name] | set(module["allowedExternalImports"])
        for path in sorted(sources):
            code = code_only(path.read_text())
            for match in IMPORT.finditer(code):
                if match[1] not in allowed:
                    line = code.count("\n", 0, match.start(1)) + 1
                    errors.append(f"{path.relative_to(root)}:{line}: {name} cannot import {match[1]}.")
            if module.get("deterministicSourcesOnly") and IMPURE.search(code):
                errors.append(f"{path.relative_to(root)}: {name} must take dates and IDs as input.")
    return errors


def verify() -> None:
    def module(path: str, layer: str, deps: list[str], **extra: object) -> dict[str, object]:
        base = {"path": path, "layer": layer, "allowedInternalDeps": deps, "allowedExternalImports": ["Foundation"]}
        return {**base, "requiresUnitTests": False, **extra}

    def errors_for(change) -> str:
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            modules = {"Low": module("Packages/Low", "low", []), "High": module("Packages/High", "high", ["Low"])}
            files = {
                "Packages/Low/Sources/Low.swift": 'import Foundation\n// import UIKit\nlet a = "import UIKit"\n',
                "Packages/High/Sources/High.swift": "public import struct Low.Thing\n",
            }
            change(modules, files)
            layers = [{"name": "low", "rank": 0}, {"name": "high", "rank": 1}]
            (root / "monorepo.json").write_text(json.dumps({"layers": layers, "modules": modules}))
            for path, text in files.items():
                (root / path).parent.mkdir(parents=True, exist_ok=True)
                (root / path).write_text(text)
            return "\n".join(check(root))

    low = "Packages/Low/Sources/Low.swift"
    cases = {
        "": lambda modules, files: None,
        "Low.swift:2: Low cannot import UIKit": lambda modules, files: files.update({low: "\n@testable import UIKit\n"}),
        "Low cannot import High": lambda modules, files: files.update({low: "import High\n"}),
        "Circular dependency": lambda modules, files: modules["Low"].update(allowedInternalDeps=["High"]),
        "not in a lower layer": lambda modules, files: modules["Low"].update(layer="high"),
        "unknown dependency": lambda modules, files: modules["High"].update(allowedInternalDeps=["Low", "Gone"]),
        "Packages/Extra is not declared": lambda modules, files: files.update({"Packages/Extra/A.swift": ""}),
        "no unit tests": lambda modules, files: modules["Low"].update(requiresUnitTests=True),
        "no Swift sources": lambda modules, files: files.pop(low),
        "must take dates": lambda modules, files: (
            modules["Low"].update(deterministicSourcesOnly=True),
            files.update({low: "let now = Date()\n"}),
        ),
    }
    for expected, change in cases.items():
        found = errors_for(change)
        if expected not in found or (not expected and found):
            sys.exit(f"arch-check self-test failed: expected '{expected or 'no errors'}', got '{found}'")
    print(f"Architecture self-test passed ({len(cases)} cases).")


if sys.argv[1] == "--verify":
    verify()
else:
    root = Path.cwd()
    problems = check(root)
    tracked = subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True).stdout
    if re.search(r"\.xcodeproj/", tracked):
        problems.append("Generated .xcodeproj files are tracked. Edit project.yml and run ./scripts/gen-xcode.sh.")
    if problems:
        sys.exit("\n".join(f"ARCH-CHECK ERROR: {problem}" for problem in problems))
    print("Module boundaries verified (0 cycles, 0 violations).")
PY
