#!/usr/bin/env bash
# Deterministic Swift Mutation Testing harness for pure Spindle packages.
# Proves tests are behavioral (not tautological) by mutating logic operators/boundaries
# and failing if surviving mutants drop the kill score below MIN_KILL_SCORE.
#
# Usage:
#   ./scripts/mutation-test.sh [--min-score 80] [--max-mutants 24] [--changed-since <ref>] [file1.swift ...]
#
# --changed-since mutates only lines this branch changed, so the score judges the change and not whichever
# old code the sample happens to hit. Without it the sample covers every package.
# When no test could ever tell a mutant apart, say why on that line or the one above:
#   // mutant-equivalent: <reason>
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

min_score=80
max_mutants=24
target_files=()
changed_since=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --min-score) min_score="$2"; shift 2 ;;
        --max-mutants) max_mutants="$2"; shift 2 ;;
        --changed-since) changed_since="$2"; shift 2 ;;
        *) target_files+=("$1"); shift ;;
    esac
done

if [[ ${#target_files[@]} -eq 0 ]]; then
    # Byte order, because the sample depends on file order and locales differ between a Mac and CI.
    while IFS= read -r f; do
        target_files+=("$f")
    done < <(find Packages/SpindleDomain/Sources Packages/SpindleAnalytics/Sources Packages/SpindleSync/Sources Packages/SpindleClew/Sources Packages/SpindleVision/Sources -name '*.swift' -type f | LC_ALL=C sort)
fi

python3 - "$REPO_ROOT" "$min_score" "$max_mutants" "$changed_since" "${target_files[@]}" <<'PY'
from __future__ import annotations
import os
import re
import signal
import subprocess
import sys

repo_root = sys.argv[1]
min_score = int(sys.argv[2])
max_mutants = int(sys.argv[3])
changed_since = sys.argv[4]
target_files = sys.argv[5:]
test_timeout = int(os.environ.get("SPINDLE_MUTANT_TIMEOUT_SECONDS", "90"))

MUTATIONS = [
    (" <= ", " < "),
    (" >= ", " > "),
    (" > ", " >= "),
    (" < ", " <= "),
    (" == ", " != "),
    (" != ", " == "),
    (" + ", " - "),
    (" / Double(", " * Double("),
    ("guard !", "guard "),
]

COMPARATORS = (".sorted {", ".sorted(by:", ".min {", ".min(by:", ".max {", ".max(by:")

active_backup: tuple[str, str] | None = None
active_test: subprocess.Popen[str] | None = None

def restore_backup():
    global active_backup
    if active_backup is not None:
        path, original = active_backup
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(original)
        active_backup = None

def descendants(pid: int) -> list[int]:
    """Every process started below `pid`. SwiftPM runs the tests in a process group of their own."""
    children: dict[int, list[int]] = {}
    for row in subprocess.check_output(["ps", "-axo", "pid=,ppid="], text=True).splitlines():
        child, parent = map(int, row.split())
        children.setdefault(parent, []).append(child)
    found: list[int] = []
    waiting = [pid]
    while waiting:
        below = children.get(waiting.pop(), [])
        found += below
        waiting += below
    return found

def stop_test(proc: subprocess.Popen[str]) -> None:
    for pid in [*descendants(proc.pid), proc.pid]:
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass

def handle_signal(signum, _frame):
    if active_test is not None:
        stop_test(active_test)
    restore_backup()
    sys.exit(128 + signum)

signal.signal(signal.SIGINT, handle_signal)
signal.signal(signal.SIGTERM, handle_signal)

def ios_only_lines(lines: list[str]) -> set[int]:
    """Lines inside `#if ... os(iOS)` blocks, which the macOS test host never compiles."""
    skipped: set[int] = set()
    stack: list[bool] = []
    for idx, line in enumerate(lines):
        directive = line.strip()
        if directive.startswith("#if "):
            stack.append("os(iOS)" in directive and "||" not in directive and "!os(iOS)" not in directive)
        elif directive.startswith(("#else", "#elseif")) and stack:
            stack[-1] = False
        elif directive.startswith("#endif") and stack:
            stack.pop()
        elif any(stack):
            skipped.add(idx)
    return skipped

EQUIVALENT_RE = re.compile(r"//\s*mutant-equivalent:\s*\S")

def changed_lines(ref: str) -> dict[str, set[int]]:
    """Zero-based line numbers added or changed since this branch left `ref`, by file."""
    diff = subprocess.check_output(
        ["git", "diff", "--merge-base", ref, "--unified=0", "--no-color", "--no-ext-diff", "--", "*.swift"],
        cwd=repo_root,
        text=True,
    )
    changed: dict[str, set[int]] = {}
    current: set[int] = set()
    for line in diff.splitlines():
        if line.startswith("+++ "):
            current = changed.setdefault(line[4:].removeprefix("b/"), set())
        elif hunk := re.match(r"@@ -\S+ \+(\d+)(?:,(\d+))? @@", line):
            start = int(hunk[1]) - 1
            current.update(range(start, start + int(hunk[2] or 1)))
    return changed

changed = changed_lines(changed_since) if changed_since else None

# Collect candidate mutation sites across target files.
candidates: list[tuple[str, int, str, str, str]] = []
for rel_path in target_files:
    abs_path = os.path.join(repo_root, rel_path) if not os.path.isabs(rel_path) else rel_path
    with open(abs_path, "r", encoding="utf-8") as fh:
        lines = fh.readlines()
    uncompiled = ios_only_lines(lines)
    in_scope = None if changed is None else changed.get(os.path.relpath(abs_path, repo_root), set())
    for idx, line in enumerate(lines):
        stripped = line.strip()
        if (
            not stripped
            or idx in uncompiled
            or (in_scope is not None and idx not in in_scope)
            or EQUIVALENT_RE.search(line)
            or (idx > 0 and lines[idx - 1].strip().startswith("//") and EQUIVALENT_RE.search(lines[idx - 1]))
            or stripped.startswith("//")
            or stripped.startswith("///")
            or stripped.startswith("import ")
            or stripped.startswith("public import ")
            or "let emailPattern" in stripped
            or "actionableNudge:" in stripped
            or "outcomeSummary:" in stripped
            or "triggerSummary:" in stripped
        ):
            continue
        for old, new in MUTATIONS:
            if old in line:
                nearby = "".join(lines[max(0, idx - 4) : idx + 1])
                # Probe order direction in sorting closures, also when they span lines. Including equality there only
                # violates the comparator contract and often leaves observable order intact.
                if old == " < " and any(token in nearby for token in COMPARATORS):
                    new = " > "
                elif old == " > " and any(token in nearby for token in COMPARATORS):
                    new = " < "
                mutated = line.replace(old, new, 1)
                if mutated != line:
                    candidates.append((abs_path, idx, old.strip(), new.strip(), mutated))
                    break

if not candidates:
    print("No mutation sites found.")
    sys.exit(0)

# Deterministically stride across all files so every module gets mutated within max_mutants.
if len(candidates) > max_mutants:
    step = len(candidates) / max_mutants
    selected = [candidates[int(i * step)] for i in range(max_mutants)]
else:
    selected = candidates

killed = 0
survived: list[str] = []
stillborn = 0

test_script = os.path.join(repo_root, "scripts", "test.sh")

# The unchanged code has to pass, or a broken test would count as a killed mutant. This also builds everything
# once, so that no mutant spends its time limit on a cold build.
baseline = subprocess.run(
    [test_script], cwd=repo_root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace"
)
if baseline.returncode != 0:
    sys.stderr.write(baseline.stdout[-4000:] + "\nERROR: The tests fail without any mutation.\n")
    sys.exit(1)

try:
    for abs_path, line_idx, old_op, new_op, mutated_line in selected:
        with open(abs_path, "r", encoding="utf-8") as fh:
            original_content = fh.read()
        lines = original_content.splitlines(keepends=True)
        lines[line_idx] = mutated_line

        active_backup = (abs_path, original_content)
        with open(abs_path, "w", encoding="utf-8") as fh:
            fh.writelines(lines)

        rel = os.path.relpath(abs_path, repo_root)
        timed_out = False
        with subprocess.Popen(
            [test_script],
            cwd=repo_root,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            # Interleaved test output can split a multi-byte character.
            errors="replace",
            start_new_session=True,
        ) as proc:
            active_test = proc
            try:
                output, _ = proc.communicate(timeout=test_timeout)
            except subprocess.TimeoutExpired:
                stop_test(proc)
                output, _ = proc.communicate()
                timed_out = True
            finally:
                active_test = None
                restore_backup()

        if timed_out:
            if "Build complete!" not in output:
                sys.stderr.write(f"ERROR: Build for {rel}:{line_idx + 1} timed out.\n")
                sys.exit(1)
            killed += 1
            print(f"Mutation timed out after {test_timeout}s in tests: {rel}:{line_idx + 1}", flush=True)
        elif proc.returncode == 0:
            survived.append(f"{rel}:{line_idx + 1}: mutated `{old_op}` -> `{new_op}` SURVIVED")
        else:
            if "error: emit-module command failed" in output or "error: cannot convert" in output or "Build complete!" not in output:
                stillborn += 1
            else:
                killed += 1
finally:
    restore_backup()

evaluated = killed + len(survived)
score = 100.0 if evaluated == 0 else (killed * 100.0 / evaluated)

print(
    f"Mutation testing: {killed}/{evaluated} killed ({score:.1f}%, min {min_score}%, {stillborn} stillborn)"
)
if survived:
    for s in survived:
        sys.stderr.write(f"MUTANT SURVIVED: {s}\n")

if score < min_score:
    sys.stderr.write(
        f"ERROR: Mutation kill score {score:.1f}% is below threshold {min_score}%. "
        "Strengthen behavioral tests to kill surviving mutants, "
        "or mark one no test can tell apart with `// mutant-equivalent: <reason>`.\n"
    )
    sys.exit(1)
PY
