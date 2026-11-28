#!/usr/bin/env bash
# Scientific Code Quality Metrics gate (inspired by Dex Horthy / CodeScene AI Engineer talks).
# Computes per-file Maintainability Index (0-100), Cyclomatic Complexity, Cognitive Nesting,
# Git Churn Hotspot Score, Monorepo Afferent/Efferent Coupling (Ca/Ce/Instability),
# and Copy-Paste Duplication Ratio. Writes JSON + Markdown reports to .build/reports/.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/.build/reports"

python3 - "$REPO_ROOT" <<'PY'
from __future__ import annotations
from collections import Counter
import json
import math
import os
import re
import subprocess
import sys

repo_root = sys.argv[1]
# Visual Studio normalized Maintainability Index (0-100): >=20 green, 10-19 warning, <10 red.
MIN_MAINTAINABILITY_INDEX = 20.0
# CodeScene-inspired composite Code Health (1.0-10.0): penalizes nesting, cognitive complexity, and bloat.
MIN_CODE_HEALTH = 7.5
MAX_COGNITIVE_PER_FILE = 30
MAX_DUPLICATION_RATIO = 0.15

with open(os.path.join(repo_root, "monorepo.json"), "r", encoding="utf-8") as fh:
    manifest = json.load(fh)

modules: dict[str, dict] = manifest["modules"]

BRANCH_RE = re.compile(r"\b(if|else\s+if|for|while|case|catch|guard|repeat)\b|(\&\&|\|\||\?)")
OPERATOR_RE = re.compile(r"(==|!=|<=|>=|&&|\|\||\+|-|\*|/|%|=|<|>|\b(if|else|for|while|guard|return|switch|case|try|throw)\b)")
IDENT_RE = re.compile(r"\b[A-Za-z_][A-Za-z0-9_]*\b")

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

    code_lines: list[str] = []
    for line in raw_lines:
        stripped = line.strip()
        if not stripped or stripped.startswith("//"):
            continue
        code_lines.append(stripped)

    sloc = max(1, len(code_lines))
    joined = "\n".join(code_lines)

    # McCabe cyclomatic complexity approximation across file.
    branches = len(BRANCH_RE.findall(joined))
    cyclomatic = 1 + branches

    # Cognitive complexity (nesting-weighted branching).
    depth = 0
    cognitive = 0
    for line in code_lines:
        if re.search(r"\b(if|for|while|switch|catch)\b", line):
            cognitive += 1 + max(0, depth - 1)
        depth += line.count("{") - line.count("}")
        depth = max(0, depth)

    # Halstead volume approximation -> normalized Maintainability Index (0..100).
    operators = OPERATOR_RE.findall(joined)
    operands = IDENT_RE.findall(joined)
    n1 = max(1, len(set(op[0] or op[1] for op in operators)))
    n2 = max(1, len(set(operands)))
    N = max(1, len(operators) + len(operands))
    vocab = max(2, n1 + n2)
    volume = N * math.log2(vocab)
    raw_mi = 171.0 - 5.2 * math.log(max(1.0, volume)) - 0.23 * cyclomatic - 16.2 * math.log(sloc)
    norm_mi = round(max(0.0, min(100.0, raw_mi * 100.0 / 171.0)), 1)

    churn = git_churn_commits(rel_path)
    hotspot_score = round(churn * (1.0 + cognitive / 10.0), 2)
    # Code Health (1.0-10.0): starts at 10.0, deducts for cognitive complexity, deep nesting, and large SLOC.
    sloc_penalty = max(0.0, (sloc - 150) / 100.0)
    cog_penalty = max(0.0, (cognitive - 8) * 0.12)
    code_health = round(max(1.0, min(10.0, 10.0 - sloc_penalty - cog_penalty)), 2)

    return {
        "file": rel_path,
        "sloc": sloc,
        "cyclomatic": cyclomatic,
        "cognitive": cognitive,
        "maintainabilityIndex": norm_mi,
        "codeHealth": code_health,
        "gitChurnCommits": churn,
        "hotspotScore": hotspot_score,
        "normalizedLines": code_lines,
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
    if m["maintainabilityIndex"] < MIN_MAINTAINABILITY_INDEX:
        violations.append(
            f"{m['file']}: Maintainability Index {m['maintainabilityIndex']} < {MIN_MAINTAINABILITY_INDEX}"
        )
    if m["codeHealth"] < MIN_CODE_HEALTH:
        violations.append(
            f"{m['file']}: Code Health {m['codeHealth']}/10 < {MIN_CODE_HEALTH}"
        )
    if m["cognitive"] > MAX_COGNITIVE_PER_FILE:
        violations.append(
            f"{m['file']}: Cognitive complexity {m['cognitive']} > {MAX_COGNITIVE_PER_FILE}"
        )

if duplication_ratio > MAX_DUPLICATION_RATIO:
    violations.append(
        f"Copy-paste duplication ratio {duplication_ratio:.1%} > {MAX_DUPLICATION_RATIO:.0%}"
    )

avg_mi = round(
    sum(m["maintainabilityIndex"] for m in file_metrics) / max(1, len(file_metrics)),
    1,
)
avg_health = round(
    sum(m["codeHealth"] for m in file_metrics) / max(1, len(file_metrics)),
    2,
)

report = {
    "summary": {
        "productionFiles": len(file_metrics),
        "totalSloc": sum(m["sloc"] for m in file_metrics),
        "averageMaintainabilityIndex": avg_mi,
        "averageCodeHealth": avg_health,
        "minMaintainabilityIndex": min((m["maintainabilityIndex"] for m in file_metrics), default=100.0),
        "minCodeHealth": min((m["codeHealth"] for m in file_metrics), default=10.0),
        "maxCognitiveComplexity": max((m["cognitive"] for m in file_metrics), default=0),
        "duplicationRatio": duplication_ratio,
        "passed": len(violations) == 0,
    },
    "thresholds": {
        "minMaintainabilityIndex": MIN_MAINTAINABILITY_INDEX,
        "minCodeHealth": MIN_CODE_HEALTH,
        "maxCognitivePerFile": MAX_COGNITIVE_PER_FILE,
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
    f"- **Average Code Health:** {avg_health} / 10.0 (min threshold {MIN_CODE_HEALTH})",
    f"- **Average Maintainability Index:** {avg_mi} / 100 (VS green threshold >= {MIN_MAINTAINABILITY_INDEX})",
    f"- **Max cognitive complexity:** {report['summary']['maxCognitiveComplexity']} (max threshold {MAX_COGNITIVE_PER_FILE})",
    f"- **Duplication ratio:** {duplication_ratio:.1%} (max threshold {MAX_DUPLICATION_RATIO:.0%})",
    "",
    "| File | SLOC | Cyclomatic | Cognitive | Health | MI (0-100) | Churn | Hotspot |",
    "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
]
for m in report["files"]:
    md_lines.append(
        f"| `{m['file']}` | {m['sloc']} | {m['cyclomatic']} | {m['cognitive']} "
        f"| {m['codeHealth']} | {m['maintainabilityIndex']} | {m['gitChurnCommits']} | {m['hotspotScore']} |"
    )

md_path = os.path.join(repo_root, ".build", "reports", "code-metrics.md")
with open(md_path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(md_lines) + "\n")

if violations:
    for v in violations:
        sys.stderr.write(f"METRICS ERROR: {v}\n")
    sys.exit(1)

print(
    f"Code metrics passed (avg Code Health {avg_health}/10, avg MI {avg_mi}/100, "
    f"max cognitive {report['summary']['maxCognitiveComplexity']}, duplication {duplication_ratio:.1%})."
)
PY
