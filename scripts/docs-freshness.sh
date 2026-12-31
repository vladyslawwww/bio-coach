#!/usr/bin/env bash
# Deterministic Docs Freshness Gate: if a doc references deleted files or broken relative links, fail.
# Keeps documentation strictly up to date and deletes stale guidance instead of letting it rot.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

python3 - "$REPO_ROOT" <<'PY'
from __future__ import annotations
import json
import os
import re
import sys

repo_root = sys.argv[1]
errors: list[str] = []
SKIP_DIRS = {".git", ".build", ".swiftpm", "DerivedData", "BioCoach.xcodeproj"}
# Vendored skills stay byte-identical to upstream; scripts/vendored-skills.sh guards them instead.
with open(".agents/vendored-skills.json", encoding="utf-8") as fh:
    VENDORED = {os.path.normpath(f".agents/skills/{skill['name']}") for skill in json.load(fh)["skills"]}

LINK_RE = re.compile(r"\[[^\]]+\]\(([^)#]+)(?:#[^)]*)?\)")
md_files: list[str] = []

for root, dirs, files in os.walk(repo_root):
    dirs[:] = [
        d for d in dirs
        if d not in SKIP_DIRS and os.path.relpath(os.path.join(root, d), repo_root) not in VENDORED
    ]
    for fname in sorted(files):
        if fname.endswith(".md"):
            abs_path = os.path.join(root, fname)
            if not os.path.islink(abs_path):
                md_files.append(abs_path)

links_checked = 0
for abs_md in md_files:
    rel_md = os.path.relpath(abs_md, repo_root)
    base_dir = os.path.dirname(abs_md)
    with open(abs_md, "r", encoding="utf-8") as fh:
        lines = fh.readlines()
    in_code = False
    for idx, line in enumerate(lines, start=1):
        if line.strip().startswith("```"):
            in_code = not in_code
            continue
        if in_code:
            continue
        for match in LINK_RE.finditer(line):
            target = match.group(1).strip()
            if not target or target.startswith(("http://", "https://", "mailto:", "#")):
                continue
            links_checked += 1
            resolved = os.path.normpath(os.path.join(base_dir, target))
            if not os.path.exists(resolved):
                errors.append(f"{rel_md}:{idx}: broken markdown link '{target}' (stale doc reference).")

if errors:
    for err in errors:
        sys.stderr.write(f"DOCS-FRESHNESS ERROR: {err}\n")
    sys.stderr.write(f"Docs freshness check failed with {len(errors)} stale link(s).\n")
    sys.exit(1)

print(f"Docs freshness verified ({len(md_files)} markdown files, {links_checked} links, 0 stale links).")
PY
