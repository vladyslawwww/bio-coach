#!/usr/bin/env bash
# Scientific Code Quality Metrics gate (inspired by Dex Horthy / CodeScene AI Engineer talks).
# Gates nesting-weighted branching per function and the copy-paste ratio. Reports hotspots and module coupling.
# Sums over a whole file are never gated: they only measure length, so they push agents to split one type
# into pieces and loosen `private`. SwiftLint owns file, type and function length.
# Writes JSON + Markdown reports to .build/reports/. `--verify` tests the scoring itself.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/.build/reports"

python3 - "$REPO_ROOT" "$@" <<'PY'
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

# Comments and string literals, so that a brace or keyword inside them counts for nothing.
LITERAL_RE = re.compile(
    r'//[^\n]*|/\*.*?\*/|(?P<hashes>#*)"""(?s:.*?)"""(?P=hashes)|(?P<raw>#+)".*?"(?P=raw)|"(?:\\.|[^"\\\n])*"',
    re.DOTALL,
)
TYPE_RE = re.compile(r"(?<![.\w])(class|struct|enum|extension|actor|protocol)\s+(?!func\b|var\b|let\b|subscript\b)[\w`]")
DECLARATION_RE = re.compile(r"(?<![.\w])(?:func|init|deinit|subscript|var|let)\b")
TOKEN_RE = re.compile(r"[{}]|(?<![.\w])(?:if|for|while|switch|catch)\b(?!\s*:)")

def code_bodies(source: str) -> list[dict]:
    """Every outermost block that holds code: functions, accessors, observers, closures, `init` and `deinit`.

    `cognitive` adds one per branch, and one more for each level the branch is nested in.
    """
    code = LITERAL_RE.sub(lambda m: re.sub(r"[^\n]", " ", m[0]), source)
    bodies: list[dict] = []
    body: dict | None = None
    type_depth = depth = header_start = 0
    for token in TOKEN_RE.finditer(code):
        if token[0] == "{":
            header = code[header_start : token.start()]
            if body is not None:
                depth += 1
            elif TYPE_RE.search(header):
                type_depth += 1
            else:
                start = max((m.start() for m in DECLARATION_RE.finditer(header)), default=0)
                body = {
                    "line": code.count("\n", 0, header_start + start) + 1,
                    "name": " ".join(header[start:].split())[:80],
                    "cognitive": 0,
                }
                depth = 1
        elif token[0] == "}":
            if body is None:
                type_depth = max(0, type_depth - 1)
            else:
                depth -= 1
                if depth == 0:
                    bodies.append(body)
                    body = None
        elif body is not None:
            body["cognitive"] += depth
        if body is None:
            header_start = token.end()
    if body is not None or type_depth:
        raise ValueError("unbalanced braces")
    return bodies

def verify() -> None:
    """Self-test: every kind of body is scored, and text that only looks like code is not."""
    nested = "for a in b { if a { } }"  # 1 + 2
    cases = [
        ("function", "struct A { func f() { %s } }", 3),
        ("closure default in the signature", "func f(\n    now: () -> Date = { .now }\n) async {\n%s }", 3),
        ("after a protocol", "protocol P {\n    func a()\n}\nfunc work() { %s }", 3),
        ("observer of a value", "class A { var total = 0 { didSet { %s } } }", 5),
        ("stored closure", "enum A { static let work: () -> Void = { %s } }", 3),
        ("deinit", "final class A { deinit { %s } }", 3),
        ("brace in a string", 'func f() { let close = "}"; %s }', 3),
        ("brace in a comment", "func f() { // }\n /* } */ %s }", 3),
        ("brace in a raw string", 'func f() { let a = #"}" "}"#; %s }', 3),
        ("type in a function", "func f() { struct B { func g() { %s } } }", 7),
        ("class function", "class A { class func f() { %s } }", 3),
        ("words that are labels", "func f() { wait(for: a, while: b); x.if }%.0s", 0),
    ]
    for name, source, expected in cases:
        found = max((b["cognitive"] for b in code_bodies(source % nested)), default=0)
        if found != expected:
            sys.exit(f"ERROR: code metrics case failed: {name} scored {found}, expected {expected}")
    print(f"Code metrics verified ({len(cases)} cases).")

if sys.argv[2:] == ["--verify"]:
    verify()
    sys.exit(0)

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

    try:
        functions = code_bodies("".join(raw_lines))
    except ValueError as error:
        sys.exit(f"METRICS ERROR: {rel_path}: {error}. Fix code_bodies() so the file can be scored.")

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
