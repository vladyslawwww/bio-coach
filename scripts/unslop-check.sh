#!/usr/bin/env bash
# Deterministic Unslop linter (Lauren Tan pstack/unslop + Matt Pocock prose rules).
# Usage:
#   ./scripts/unslop-check.sh --repo
#   ./scripts/unslop-check.sh --commit-msg <path-to-commit-msg-file>
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

mode="${1:---repo}"
target_file="${2:-}"

python3 - "$mode" "$target_file" <<'PY'
from __future__ import annotations
import os
import re
import sys

mode = sys.argv[1]
target_file = sys.argv[2]

SLOP_PATTERNS = [
    (r"\u2014", "em-dash (use a period or comma instead)"),
    (r"\u2013", "en-dash (use a hyphen or words instead)"),
    (r"[\u201c\u201d\u2018\u2019]", "curly quote (use straight quotes)"),
    (r"\b(delve|pivotal|tapestry|vibrant|breathtaking|groundbreaking|nestled|indelible)\b", "AI buzzword"),
    (r"\b(testament to|evolving landscape|setting the stage for|deeply rooted)\b", "significance inflation"),
    (r"\b(serves as|stands as|boasts)\b", "copula avoidance (use 'is' or 'has')"),
    (r"\b(utilize|utilizes|utilized|utilizing|leverage|leverages|leveraged|leveraging)\b", "inflated verb (use 'use')"),
    (r"\b(in order to|due to the fact that|it is important to note)\b", "filler phrase"),
    (r"\b(I hope this helps|Certainly!|Of course!|Great question!|Found the smoking gun)\b", "chatbot artifact"),
    (r"\bit(?:'s| is) not just\b", "negative parallelism ('It is not just X, it is Y')"),
]

EMOJI_HEADING_RE = re.compile(
    r"^\s*#{1,6}\s+.*[\U0001F300-\U0001FAFF\u2600-\u27BF]"
)

def scan_text(path: str, text: str, check_headings: bool = True) -> list[str]:
    issues: list[str] = []
    in_code_block = False
    for lineno, raw_line in enumerate(text.splitlines(), start=1):
        stripped = raw_line.strip()
        if stripped.startswith("```"):
            in_code_block = not in_code_block
            continue
        if in_code_block:
            continue
        if check_headings and EMOJI_HEADING_RE.search(raw_line):
            issues.append(f"{path}:{lineno}: decorative emoji in heading")
        for pattern, label in SLOP_PATTERNS:
            if re.search(pattern, raw_line, flags=re.IGNORECASE):
                issues.append(f"{path}:{lineno}: unslop violation ({label})")
    return issues

errors: list[str] = []

if mode == "--commit-msg":
    if not target_file or not os.path.exists(target_file):
        sys.stderr.write("ERROR: --commit-msg requires a valid file path\n")
        sys.exit(1)
    with open(target_file, "r", encoding="utf-8") as fh:
        lines = [l for l in fh.read().splitlines() if not l.lstrip().startswith("#")]
    if not lines or not lines[0].strip():
        errors.append("Commit message cannot be empty.")
    else:
        subject = lines[0].strip()
        if len(subject) > 72:
            errors.append(f"Commit subject exceeds 72 chars ({len(subject)}): {subject}")
        if re.search(r"[\U0001F300-\U0001FAFF\u2600-\u27BF]", subject):
            errors.append("Commit subject must not contain decorative emojis.")
        errors.extend(scan_text(target_file, "\n".join(lines), check_headings=False))
elif mode == "--repo":
    skip_paths = {
        ".agents/skills/unslop/SKILL.md",
        "scripts/unslop-check.sh",
    }
    md_files: list[str] = []
    for root, dirs, files in os.walk("."):
        dirs[:] = [
            d for d in dirs
            if d not in {".git", ".build", ".swiftpm", "DerivedData", "BioCoach.xcodeproj"}
        ]
        for fname in files:
            rel = os.path.normpath(os.path.join(root, fname))
            if rel in skip_paths:
                continue
            if fname.endswith(".md"):
                md_files.append(rel)
            elif fname.endswith(".swift"):
                with open(rel, "r", encoding="utf-8") as fh:
                    comment_lines = []
                    for idx, line in enumerate(fh.read().splitlines(), start=1):
                        if "//" in line:
                            comment_part = line.split("//", 1)[1]
                            for pattern, label in SLOP_PATTERNS:
                                if re.search(pattern, comment_part, flags=re.IGNORECASE):
                                    errors.append(f"{rel}:{idx}: comment unslop violation ({label})")
    for path in sorted(md_files):
        with open(path, "r", encoding="utf-8") as fh:
            errors.extend(scan_text(path, fh.read(), check_headings=True))
else:
    sys.stderr.write(f"Unknown mode: {mode}\n")
    sys.exit(1)

if errors:
    for err in errors:
        sys.stderr.write(f"UNSLOP ERROR: {err}\n")
    sys.stderr.write(f"Unslop check failed with {len(errors)} violation(s).\n")
    sys.exit(1)

print("Unslop check passed (0 violations).")
PY
