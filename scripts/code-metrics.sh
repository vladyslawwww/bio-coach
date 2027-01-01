#!/usr/bin/env bash
# Scientific Code Quality Metrics gate (inspired by Dex Horthy / CodeScene AI Engineer talks).
# Gates nesting-weighted branching per function and the copy-paste ratio. Reports hotspots and module coupling.
# Sums over a whole file are never gated: they only measure length, so they push agents to split one type
# into pieces and loosen `private`. SwiftLint owns file, type and function length.
# Writes JSON + Markdown reports to .build/reports/.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/.build/reports"

python3 - "$REPO_ROOT" <<'PY'
from __future__ import annotations
from collections import Counter
import json
import os
import re
import subprocess
import sys

repo_root = sys.argv[1]
MAX_COGNITIVE_PER_FUNCTION = 25
MAX_DUPLICATION_RATIO = 0.15

with open(os.path.join(repo_root, "monorepo.json"), "r", encoding="utf-8") as fh:
    manifest = json.load(fh)

modules: dict[str, dict] = manifest["modules"]

BRANCH_RE = re.compile(r"\b(if|for|while|switch|catch)\b")
BODY_RE = re.compile(r"\b(func\s|init[?!]?\s*[(<]|subscript\s*[(<])|\bvar\s+\w+[^={]*\{")

def git_churn_commits(rel_path: str) -> int:
    try:
        out = subprocess.check_output(
            ["git", "rev-list", "--count", "HEAD", "--", rel_path],
            cwd=repo_root,
            stderr=subprocess.DEVNULL,
            text=True,
        ).strip()
        return int(out) if out.isdigit() else 1
    except Exception:
        return 1

def analyze_swift_file(abs_path: str, rel_path: str) -> dict:
    with open(abs_path, "r", encoding="utf-8") as fh:
        raw_lines = fh.readlines()

    code_lines: list[tuple[int, str]] = []
    for number, line in enumerate(raw_lines, start=1):
        stripped = line.strip()
        if not stripped or stripped.startswith("//"):
            continue
        code_lines.append((number, stripped))

    # Nesting-weighted branching of each function, initializer, subscript and computed property.
    functions: list[dict] = []
    current: dict | None = None
    depth = 0
    for number, line in code_lines:
        if current is None and BODY_RE.search(line):
            current = {"line": number, "name": line[:80], "cognitive": 0, "depth": depth, "open": False}
        elif current is not None and current["open"] and BRANCH_RE.search(line):
            current["cognitive"] += 1 + max(0, depth - current["depth"] - 1)
        depth = max(0, depth + line.count("{") - line.count("}"))
        if current is None:
            continue
        if depth > current["depth"]:
            current["open"] = True
        elif current["open"] or "{" in line:
            functions.append(current)
            current = None

    worst = max(functions, key=lambda f: f["cognitive"], default=None)
    cognitive = sum(f["cognitive"] for f in functions)
    churn = git_churn_commits(rel_path)

    return {
        "file": rel_path,
        "sloc": len(code_lines),
        "maxFunctionCognitive": worst["cognitive"] if worst else 0,
        "functions": functions,
        "gitChurnCommits": churn,
        "hotspotScore": round(churn * (1.0 + cognitive / 10.0), 2),
        "normalizedLines": [line for _, line in code_lines],
    }

file_metrics: list[dict] = []
all_windows: list[tuple[str, tuple[str, ...]]] = []

for mod_name, cfg in sorted(modules.items()):
    src_dir = os.path.join(repo_root, cfg["path"], "Sources")
    if not os.path.isdir(src_dir):
        continue
    for root, _, files in os.walk(src_dir):
        for fname in sorted(files):
            if not fname.endswith(".swift"):
                continue
            abs_path = os.path.join(root, fname)
            rel_path = os.path.relpath(abs_path, repo_root)
            m = analyze_swift_file(abs_path, rel_path)
            m["module"] = mod_name
            lines = m.pop("normalizedLines")
            # 6-line sliding window copy-paste detector.
            for idx in range(0, max(0, len(lines) - 5)):
                window = tuple(lines[idx : idx + 6])
                if sum(len(l) for l in window) >= 80:
                    all_windows.append((rel_path, window))
            file_metrics.append(m)

window_counts = Counter(w for _, w in all_windows)
duplicate_windows = sum(1 for _, w in all_windows if window_counts[w] > 1)
duplication_ratio = round(
    (duplicate_windows / len(all_windows)) if all_windows else 0.0,
    4,
)

# Module coupling metrics (Afferent Ca, Efferent Ce, Instability I = Ce / (Ca + Ce)).
afferent: dict[str, int] = {m: 0 for m in modules}
efferent: dict[str, int] = {}
for m, cfg in modules.items():
    deps = cfg.get("allowedInternalDeps", [])
    efferent[m] = len(deps)
    for d in deps:
        if d in afferent:
            afferent[d] += 1

coupling = {}
for m in sorted(modules):
    ca = afferent[m]
    ce = efferent[m]
    instability = round(ce / (ca + ce), 2) if (ca + ce) > 0 else 0.0
    coupling[m] = {"afferentCa": ca, "efferentCe": ce, "instability": instability}

violations: list[str] = []
for m in file_metrics:
    for f in m.pop("functions"):
        if f["cognitive"] > MAX_COGNITIVE_PER_FUNCTION:
            violations.append(
                f"{m['file']}:{f['line']}: cognitive complexity {f['cognitive']} > {MAX_COGNITIVE_PER_FUNCTION} "
                f"in `{f['name']}`"
            )

if duplication_ratio > MAX_DUPLICATION_RATIO:
    violations.append(
        f"Copy-paste duplication ratio {duplication_ratio:.1%} > {MAX_DUPLICATION_RATIO:.0%}"
    )

max_cognitive = max((m["maxFunctionCognitive"] for m in file_metrics), default=0)

report = {
    "summary": {
        "productionFiles": len(file_metrics),
        "totalSloc": sum(m["sloc"] for m in file_metrics),
        "maxFunctionCognitive": max_cognitive,
        "duplicationRatio": duplication_ratio,
        "passed": len(violations) == 0,
    },
    "thresholds": {
        "maxCognitivePerFunction": MAX_COGNITIVE_PER_FUNCTION,
        "maxDuplicationRatio": MAX_DUPLICATION_RATIO,
    },
    "coupling": coupling,
    "files": sorted(file_metrics, key=lambda x: x["hotspotScore"], reverse=True),
    "violations": violations,
}

json_path = os.path.join(repo_root, ".build", "reports", "code-metrics.json")
with open(json_path, "w", encoding="utf-8") as fh:
    json.dump(report, fh, indent=2)

md_lines = [
    "### Code quality scientific metrics",
    "",
    f"- **Production files:** {report['summary']['productionFiles']} ({report['summary']['totalSloc']} SLOC)",
    f"- **Highest cognitive complexity of a function:** {max_cognitive} (max threshold {MAX_COGNITIVE_PER_FUNCTION})",
    f"- **Duplication ratio:** {duplication_ratio:.1%} (max threshold {MAX_DUPLICATION_RATIO:.0%})",
    "",
    "| File | SLOC | Worst function | Churn | Hotspot |",
    "| --- | ---: | ---: | ---: | ---: |",
]
for m in report["files"]:
    md_lines.append(
        f"| `{m['file']}` | {m['sloc']} | {m['maxFunctionCognitive']} | {m['gitChurnCommits']} | {m['hotspotScore']} |"
    )

md_path = os.path.join(repo_root, ".build", "reports", "code-metrics.md")
with open(md_path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(md_lines) + "\n")

if violations:
    for v in violations:
        sys.stderr.write(f"METRICS ERROR: {v}\n")
    sys.exit(1)

print(
    f"Code metrics passed (highest cognitive complexity of a function {max_cognitive}, "
    f"duplication {duplication_ratio:.1%})."
)
PY
