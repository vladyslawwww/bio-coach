#!/usr/bin/env bash
# Deterministic Security & Supply-Chain Scanner (runs BOTH locally in check.sh AND in CI).
# Checks:
# 1. Hardcoded secrets, API keys, and private keys across the repo.
# 2. Apple/iOS transport & privacy hygiene (no NSAllowsArbitraryLoads, no non-loopback http://, no 0.0.0.0 binds).
# 3. GitHub Actions workflow security (explicit permissions:, no untrusted event body shell injection).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/.build/reports"

python3 - "$REPO_ROOT" <<'PY'
from __future__ import annotations
import json
import os
import re
import sys

repo_root = sys.argv[1]
errors: list[str] = []

SECRET_PATTERNS = [
    (r"sk-ant-[A-Za-z0-9_-]{20,}", "Anthropic API key"),
    (r"sk-(?:proj-)?[A-Za-z0-9_-]{24,}", "OpenAI API key"),
    (r"ghp_[A-Za-z0-9]{25,}", "GitHub personal access token"),
    (r"github_pat_[A-Za-z0-9_]{30,}", "GitHub fine-grained token"),
    (r"AIza[0-9A-Za-z_-]{30,}", "Google API key"),
    (r"AKIA[0-9A-Z]{16}", "AWS access key ID"),
    (r"-----BEGIN (?:RSA |EC |OPENSSH |PGP )?PRIVATE KEY-----", "Private key block"),
]

SKIP_DIRS = {".git", ".build", ".swiftpm", "DerivedData", "BioCoach.xcodeproj"}
SKIP_SECRET_FILES = {".swiftlint.yml", "scripts/security-scan.sh"}

files_scanned = 0

for root, dirs, files in os.walk(repo_root):
    dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
    for fname in sorted(files):
        abs_path = os.path.join(root, fname)
        if os.path.islink(abs_path):
            continue
        rel = os.path.relpath(abs_path, repo_root)
        if not any(
            rel.endswith(ext)
            for ext in (".swift", ".yml", ".yaml", ".json", ".sh", ".md", ".html", ".toml", ".plist")
        ):
            continue
        files_scanned += 1
        with open(abs_path, "r", encoding="utf-8", errors="ignore") as fh:
            content = fh.read()

        # 1. Secret scanning.
        if rel not in SKIP_SECRET_FILES:
            for pattern, label in SECRET_PATTERNS:
                if re.search(pattern, content):
                    errors.append(f"{rel}: potential hardcoded secret detected ({label}).")

        # 2. Apple / iOS transport & bind hygiene.
        if rel.endswith((".swift", ".plist", "project.yml")):
            if "NSAllowsArbitraryLoads" in content:
                errors.append(f"{rel}: NSAllowsArbitraryLoads weakens App Transport Security; use HTTPS.")
            if rel.startswith(("Packages/", "Apps/")) and rel.endswith(".swift") and "/Sources/" in rel:
                for idx, line in enumerate(content.splitlines(), start=1):
                    if "http://" in line and "localhost" not in line and "127.0.0.1" not in line and not line.strip().startswith("//"):
                        errors.append(f"{rel}:{idx}: insecure non-loopback http:// URL in production Swift source.")
                    if '"0.0.0.0"' in line:
                        errors.append(f"{rel}:{idx}: binding to 0.0.0.0 exposes unauthenticated services; bind loopback or Tailscale.")

        # 3. GitHub Actions workflow supply-chain checks.
        if rel.startswith(".github/workflows/") and rel.endswith((".yml", ".yaml")):
            if not re.search(r"^permissions:", content, flags=re.MULTILINE):
                errors.append(f"{rel}: workflow must declare least-privilege top-level `permissions:`.")
            in_run_block = False
            run_indent = 0
            for idx, line in enumerate(content.splitlines(), start=1):
                stripped = line.lstrip()
                indent = len(line) - len(stripped)
                if re.match(r"^(?:-\s+)?run:\s*", stripped):
                    in_run_block = True
                    run_indent = indent
                    inline_cmd = re.sub(r"^(?:-\s+)?run:\s*", "", stripped)
                    if re.search(r"\$\{\{\s*github\.event\.", inline_cmd):
                        errors.append(
                            f"{rel}:{idx}: pass github.event.* values via `env:`, never interpolate directly in `run:`."
                        )
                    continue
                if in_run_block:
                    if stripped and indent <= run_indent:
                        in_run_block = False
                    elif re.search(r"\$\{\{\s*github\.event\.", line):
                        errors.append(
                            f"{rel}:{idx}: pass github.event.* values via `env:`, never interpolate directly in `run:`."
                        )

# 4. Confirm PrivacyRedactor remains present in BioCoachCoach.
coach_path = os.path.join(repo_root, "Packages", "BioCoachCoach", "Sources", "BioCoachCoach", "CoachContracts.swift")
if not os.path.isfile(coach_path) or "struct PrivacyRedactor" not in open(coach_path, encoding="utf-8").read():
    errors.append("PrivacyRedactor missing from Packages/BioCoachCoach.")

report = {
    "filesScanned": files_scanned,
    "violations": errors,
    "passed": len(errors) == 0,
}
with open(os.path.join(repo_root, ".build", "reports", "security-report.json"), "w", encoding="utf-8") as fh:
    json.dump(report, fh, indent=2)

if errors:
    for err in errors:
        sys.stderr.write(f"SECURITY ERROR: {err}\n")
    sys.stderr.write(f"Security scan failed with {len(errors)} violation(s).\n")
    sys.exit(1)

print(f"Security scan passed ({files_scanned} files scanned, 0 secrets, 0 ATS/workflow violations).")
PY
