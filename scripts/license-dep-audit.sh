#!/usr/bin/env bash
# Deterministic Dependency & License Analyzer (runs locally in check.sh, lefthook, and CI).
# Audits:
# 1. Root LICENSE file presence and SPDX MIT compliance.
# 2. SwiftPM Package.swift (+ Package.resolved when present) against specs/license-policy.json.
# 3. Brewfile formulas and taps against specs/license-policy.json (permissive SPDX allowlist).
# 4. GitHub Actions workflow uses: publisher allowlist and pinned refs (blocks @main/@master/@latest).
# Writes a machine-readable report to .build/reports/license-dep-report.json.
#
# Usage:
#   ./scripts/license-dep-audit.sh           (audit current repo)
#   ./scripts/license-dep-audit.sh --verify  (run built-in self-tests)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

python3 - "$REPO_ROOT" "${1:-}" <<'PY'
from __future__ import annotations
import json
import os
import re
import sys
import tempfile

repo_root = sys.argv[1]
mode = sys.argv[2]

SWIFT_PACKAGE_START_RE = re.compile(r"\.package\s*\(")
SWIFT_URL_RE = re.compile(r'url\s*:\s*"([^"]+)"')
SWIFT_PATH_RE = re.compile(r'path\s*:\s*"([^"]+)"')
BREW_LINE_RE = re.compile(r"""^\s*(brew|cask|tap)\s+(['"])([^'"]+)\2""")
USES_RE = re.compile(r"^\s*(?:-\s+)?uses:\s*([^\s#]+)")
PINNED_REF_RE = re.compile(
    r"^(?:v(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){0,2}|[0-9a-f]{40})$",
    re.ASCII,
)
FLOATING_REFS = {"main", "master", "head", "latest", "develop", "dev"}


def iter_swift_package_blocks(cleaned_swift: str) -> list[str]:
    """Extract balanced-parenthesis argument blocks for every .package(...) call."""
    blocks: list[str] = []
    for m in SWIFT_PACKAGE_START_RE.finditer(cleaned_swift):
        start = m.end()
        depth = 1
        in_str = False
        i = start
        n = len(cleaned_swift)
        while i < n and depth > 0:
            ch = cleaned_swift[i]
            if in_str:
                if ch == "\\" and i + 1 < n:
                    i += 2
                    continue
                if ch == '"':
                    in_str = False
            else:
                if ch == '"':
                    in_str = True
                elif ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        blocks.append(cleaned_swift[start:i])
                        break
            i += 1
    return blocks


def strip_swift_comments(source: str) -> str:
    out: list[str] = []
    i = 0
    n = len(source)
    depth = 0
    in_str = False
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if in_str:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(nxt)
                i += 2
                continue
            if ch == '"':
                in_str = False
            i += 1
            continue
        if depth > 0:
            if ch == "/" and nxt == "*":
                depth += 1
                i += 2
            elif ch == "*" and nxt == "/":
                depth -= 1
                i += 2
            else:
                if ch == "\n":
                    out.append("\n")
                i += 1
            continue
        if ch == '"':
            in_str = True
            out.append(ch)
            i += 1
            continue
        if ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
            continue
        if ch == "/" and nxt == "*":
            depth = 1
            i += 2
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def validate_spdx(
    license_id: str,
    allowed: set[str],
    denied_prefixes: list[str],
    context: str,
    errors: list[str],
) -> None:
    upper = license_id.strip().upper()
    for prefix in denied_prefixes:
        if upper == prefix.upper() or upper.startswith(prefix.upper() + "-"):
            errors.append(f"{context}: denied license '{license_id}' matches blocked prefix '{prefix}'.")
            return
    if license_id not in allowed:
        errors.append(f"{context}: license '{license_id}' is not in allowedSpdxLicenses.")


def audit_repo(root: str, write_report: bool = True) -> dict:
    errors: list[str] = []
    policy_path = os.path.join(root, "specs", "license-policy.json")
    if not os.path.isfile(policy_path):
        return {
            "passed": False,
            "errors": ["Missing specs/license-policy.json"],
        }

    with open(policy_path, "r", encoding="utf-8") as fh:
        policy = json.load(fh)

    project_license = str(policy.get("projectLicense", "")).strip()
    allowed_spdx = set(policy.get("allowedSpdxLicenses", []))
    denied_prefixes = [str(p) for p in policy.get("deniedSpdxPrefixes", [])]
    allowed_swift: dict[str, dict] = policy.get("swiftPackages", {})
    allowed_brew: dict[str, dict] = policy.get("brewFormulas", {})
    allowed_taps = set(policy.get("allowedBrewTaps", []))
    allowed_owners = set(policy.get("allowedWorkflowActionOwners", []))

    validate_spdx(project_license, allowed_spdx, denied_prefixes, "specs/license-policy.json projectLicense", errors)

    # 1. Root LICENSE file verification.
    license_path = os.path.join(root, "LICENSE")
    license_verified = False
    if not os.path.isfile(license_path):
        errors.append("Missing root LICENSE file.")
    else:
        with open(license_path, "r", encoding="utf-8") as fh:
            lic_text = fh.read()
        if project_license == "MIT":
            if "MIT License" not in lic_text or "Permission is hereby granted, free of charge" not in lic_text:
                errors.append("LICENSE file does not contain standard MIT License text.")
            else:
                license_verified = True
        elif project_license == "Apache-2.0":
            if "Apache License" not in lic_text or "Version 2.0" not in lic_text:
                errors.append("LICENSE file does not contain standard Apache-2.0 License text.")
            else:
                license_verified = True
        else:
            if not lic_text.strip():
                errors.append("LICENSE file is empty.")
            else:
                license_verified = True

    # 2. SwiftPM dependency & license verification (Package.swift + optional Package.resolved).
    swift_deps_found: list[dict] = []
    pkg_swift = os.path.join(root, "Package.swift")
    if not os.path.isfile(pkg_swift):
        errors.append("Missing Package.swift.")
    else:
        with open(pkg_swift, "r", encoding="utf-8") as fh:
            cleaned_swift = strip_swift_comments(fh.read())
        for arg_block in iter_swift_package_blocks(cleaned_swift):
            m_url = SWIFT_URL_RE.search(arg_block)
            m_path = SWIFT_PATH_RE.search(arg_block)
            if m_path and not m_url:
                continue
            if not m_url:
                errors.append("Package.swift: external .package(...) entry missing explicit url.")
                continue
            url = m_url.group(1)
            entry = allowed_swift.get(url)
            if entry is None:
                errors.append(
                    f"Package.swift: unapproved third-party SwiftPM dependency '{url}' "
                    "(record an ADR and add verified SPDX license to specs/license-policy.json)."
                )
                swift_deps_found.append({"url": url, "license": "UNAPPROVED"})
            else:
                lic = str(entry.get("license", "UNKNOWN"))
                validate_spdx(lic, allowed_spdx, denied_prefixes, f"SwiftPM {url}", errors)
                swift_deps_found.append({"url": url, "license": lic})

    pkg_resolved = os.path.join(root, "Package.resolved")
    if os.path.isfile(pkg_resolved):
        with open(pkg_resolved, "r", encoding="utf-8") as fh:
            resolved = json.load(fh)
        pins = resolved.get("pins")
        if pins is None and isinstance(resolved.get("object"), dict):
            pins = resolved["object"].get("pins", [])
        for pin in pins or []:
            loc = str(pin.get("location") or pin.get("repositoryURL") or "")
            if loc and loc not in allowed_swift:
                errors.append(f"Package.resolved: unapproved pinned dependency '{loc}'.")
            elif loc:
                lic = str(allowed_swift[loc].get("license", "UNKNOWN"))
                validate_spdx(lic, allowed_spdx, denied_prefixes, f"Package.resolved {loc}", errors)

    # 3. Brewfile toolchain & license audit.
    brew_found: list[dict] = []
    brewfile = os.path.join(root, "Brewfile")
    if not os.path.isfile(brewfile):
        errors.append("Missing Brewfile.")
    else:
        with open(brewfile, "r", encoding="utf-8") as fh:
            for lineno, line in enumerate(fh, start=1):
                stripped = line.strip()
                if not stripped or stripped.startswith("#"):
                    continue
                m = BREW_LINE_RE.match(line)
                if not m:
                    continue
                kind, name = m.group(1), m.group(3)
                if kind == "tap":
                    if name not in allowed_taps:
                        errors.append(f"Brewfile:{lineno}: unapproved Homebrew tap '{name}'.")
                    continue
                entry = allowed_brew.get(name)
                if entry is None:
                    errors.append(
                        f"Brewfile:{lineno}: unapproved Homebrew {kind} '{name}' "
                        "(add verified SPDX license to specs/license-policy.json)."
                    )
                    brew_found.append({"kind": kind, "name": name, "license": "UNAPPROVED"})
                else:
                    lic = str(entry.get("license", "UNKNOWN"))
                    validate_spdx(lic, allowed_spdx, denied_prefixes, f"Brewfile {name}", errors)
                    brew_found.append({"kind": kind, "name": name, "license": lic})

    # 4. GitHub Actions workflow supply-chain & ref pinning audit.
    workflow_actions: list[dict] = []
    wf_dir = os.path.join(root, ".github", "workflows")
    if os.path.isdir(wf_dir):
        for fname in sorted(os.listdir(wf_dir)):
            if not fname.endswith((".yml", ".yaml")):
                continue
            rel = os.path.join(".github", "workflows", fname)
            with open(os.path.join(wf_dir, fname), "r", encoding="utf-8") as fh:
                for lineno, line in enumerate(fh, start=1):
                    m = USES_RE.match(line)
                    if not m:
                        continue
                    ref = m.group(1).strip().strip('"').strip("'")
                    if ref.startswith("./.github/workflows/"):
                        workflow_actions.append({"workflow": rel, "uses": ref, "kind": "local"})
                        continue
                    if "@" not in ref:
                        errors.append(f"{rel}:{lineno}: action '{ref}' must pin an immutable version tag or SHA.")
                        continue
                    action_name, version_ref = ref.rsplit("@", 1)
                    owner = action_name.split("/", 1)[0]
                    if owner not in allowed_owners:
                        errors.append(
                            f"{rel}:{lineno}: unapproved GitHub Action owner '{owner}' in '{ref}'."
                        )
                    if version_ref.lower() in FLOATING_REFS or not PINNED_REF_RE.fullmatch(version_ref):
                        errors.append(
                            f"{rel}:{lineno}: action '{ref}' uses floating or non-pinned ref '@{version_ref}'."
                        )
                    workflow_actions.append(
                        {"workflow": rel, "uses": ref, "owner": owner, "ref": version_ref, "kind": "external"}
                    )

    # Validate policy entries themselves even if unused so denied licenses cannot sit dormant.
    for url, meta in allowed_swift.items():
        validate_spdx(str(meta.get("license", "UNKNOWN")), allowed_spdx, denied_prefixes, f"policy swiftPackages[{url}]", errors)
    for name, meta in allowed_brew.items():
        validate_spdx(str(meta.get("license", "UNKNOWN")), allowed_spdx, denied_prefixes, f"policy brewFormulas[{name}]", errors)

    report = {
        "projectLicense": project_license,
        "licenseFileVerified": license_verified,
        "swiftThirdPartyDependencies": swift_deps_found,
        "brewTools": brew_found,
        "workflowActionReferences": len(workflow_actions),
        "violations": errors,
        "passed": len(errors) == 0,
    }

    if write_report:
        report_dir = os.path.join(root, ".build", "reports")
        os.makedirs(report_dir, exist_ok=True)
        with open(os.path.join(report_dir, "license-dep-report.json"), "w", encoding="utf-8") as fh:
            json.dump(report, fh, indent=2)

    return report


def run_self_tests() -> None:
    with tempfile.TemporaryDirectory() as td:
        os.makedirs(os.path.join(td, "specs"))
        os.makedirs(os.path.join(td, ".github", "workflows"))

        base_policy = {
            "schemaVersion": 1,
            "projectLicense": "MIT",
            "allowedSpdxLicenses": ["MIT", "Apache-2.0"],
            "deniedSpdxPrefixes": ["GPL", "AGPL", "LGPL", "UNKNOWN"],
            "swiftPackages": {},
            "brewFormulas": {"gh": {"license": "MIT"}},
            "allowedBrewTaps": [],
            "allowedWorkflowActionOwners": ["actions"],
        }

        def write_base() -> None:
            with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
                json.dump(base_policy, fh)
            with open(os.path.join(td, "LICENSE"), "w", encoding="utf-8") as fh:
                fh.write("MIT License\nPermission is hereby granted, free of charge\n")
            with open(os.path.join(td, "Package.swift"), "w", encoding="utf-8") as fh:
                fh.write('// .package(url: "https://example.com/commented.git", from: "1.0.0")\nlet package = Package(name: "Test", targets: [])\n')
            with open(os.path.join(td, "Brewfile"), "w", encoding="utf-8") as fh:
                fh.write('brew "gh"\n')
            with open(os.path.join(td, ".github", "workflows", "ci.yml"), "w", encoding="utf-8") as fh:
                fh.write("jobs:\n  t:\n    steps:\n      - uses: actions/checkout@v4\n")

        # 1. Clean baseline passes (commented .package ignored).
        write_base()
        res = audit_repo(td, write_report=False)
        assert res["passed"] is True, res

        # 2. Missing LICENSE fails.
        os.remove(os.path.join(td, "LICENSE"))
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and any("LICENSE" in e for e in res["violations"])
        write_base()

        # 3. Unapproved SwiftPM package (including nested parens before url) fails closed.
        with open(os.path.join(td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                'let package = Package(dependencies: [.package(name: "Lib", .upToNextMajor(from: "1.0.0"), url: "https://github.com/org/lib.git")])\n'
            )
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and any("unapproved third-party SwiftPM" in e for e in res["violations"])
        write_base()

        # 4. Copyleft license in policy fails closed.
        bad_policy = dict(base_policy)
        bad_policy["swiftPackages"] = {"https://github.com/org/gpl.git": {"license": "GPL-3.0-only"}}
        with open(os.path.join(td, "specs", "license-policy.json"), "w", encoding="utf-8") as fh:
            json.dump(bad_policy, fh)
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and any("denied license" in e for e in res["violations"])
        write_base()

        # 5. Unapproved Brewfile formula and tap fail closed.
        with open(os.path.join(td, "Brewfile"), "w", encoding="utf-8") as fh:
            fh.write('tap "evil/tap"\nbrew "unknown-tool"\n')
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and len(res["violations"]) == 2
        write_base()

        # 6. Floating @main ref and untrusted action owner fail closed.
        with open(os.path.join(td, ".github", "workflows", "ci.yml"), "w", encoding="utf-8") as fh:
            fh.write("jobs:\n  t:\n    steps:\n      - uses: random-org/steal@main\n")
        res = audit_repo(td, write_report=False)
        assert res["passed"] is False and len(res["violations"]) == 2

    print("Dependency and license analyzer self-tests passed (6/6 suites).")


if mode == "--verify":
    run_self_tests()
    sys.exit(0)
if mode and mode != "--audit":
    sys.stderr.write(f"Unknown option: {mode} (expected --verify or no args)\n")
    sys.exit(2)

result = audit_repo(repo_root, write_report=True)
if not result["passed"]:
    for err in result["violations"]:
        sys.stderr.write(f"LICENSE-DEP ERROR: {err}\n")
    sys.stderr.write(f"Dependency & license audit failed with {len(result['violations'])} violation(s).\n")
    sys.exit(1)

print(
    f"Dependency & license audit passed "
    f"(LICENSE={result['projectLicense']}, "
    f"SwiftPM 3rd-party={len(result['swiftThirdPartyDependencies'])}, "
    f"Brewfile tools={len(result['brewTools'])}, "
    f"workflow actions={result['workflowActionReferences']}, 0 violations)."
)
PY
