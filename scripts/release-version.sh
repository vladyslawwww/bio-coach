#!/usr/bin/env bash
# Deterministic Semantic Versioning, build number, and CHANGELOG automation.
# Computes next SemVer from stable vX.Y.Z tags + conventional commits, validates
# strict SemVer 2.0.0 (no leading zeros/non-ASCII digits), updates project.yml
# and CHANGELOG.md idempotently, extracts version release notes, checks branch
# sync, guards stable/latest monotonic ordering, and runs --verify self-tests.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

python3 - "$@" <<'PY'
from __future__ import annotations
import argparse
import datetime as dt
import os
import re
import subprocess
import sys
import tempfile

SEMVER_NUM = r"(?:0|[1-9][0-9]*)"
SEMVER_RE = re.compile(rf"^({SEMVER_NUM})\.({SEMVER_NUM})\.({SEMVER_NUM})$", re.ASCII)
STABLE_TAG_RE = re.compile(rf"^v({SEMVER_NUM})\.({SEMVER_NUM})\.({SEMVER_NUM})$", re.ASCII)
MARKETING_RE = re.compile(
    rf'^([ \t]*MARKETING_VERSION:[ \t]*")({SEMVER_NUM}\.{SEMVER_NUM}\.{SEMVER_NUM})(")',
    re.ASCII | re.MULTILINE,
)
BUILD_RE = re.compile(r'^([ \t]*CURRENT_PROJECT_VERSION:[ \t]*")([0-9]+)(")', re.ASCII | re.MULTILINE)
ISO_DATE_RE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$", re.ASCII)
RELEASE_CHORE_RE = re.compile(r"^chore\((?:release|sync)\):", re.IGNORECASE)
BREAKING_SUBJECT_RE = re.compile(r"^[a-z]+(?:\([^)]+\))?!:")
BREAKING_BODY_RE = re.compile(r"^BREAKING[ -]CHANGE:", re.MULTILINE)
FEAT_RE = re.compile(r"^feat(?:\([^)]+\))?:")
SLOP_REPLACEMENTS = [
    ("\u2014", " - "),
    ("\u2013", "-"),
    ("\u201c", '"'),
    ("\u201d", '"'),
    ("\u2018", "'"),
    ("\u2019", "'"),
]


def run_git(
    args: list[str],
    cwd: str | None = None,
    check: bool = True,
    clean_env: bool = False,
) -> str:
    env = None
    if clean_env or cwd is not None:
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    proc = subprocess.run(
        ["git", *args],
        cwd=cwd,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    if check and proc.returncode != 0:
        raise RuntimeError(
            f"git {' '.join(args)} failed ({proc.returncode}): {proc.stderr.strip()}"
        )
    return proc.stdout


def parse_semver(ver: str) -> tuple[int, int, int]:
    m = SEMVER_RE.fullmatch(ver)
    if not m:
        raise ValueError(f"Invalid SemVer 2.0.0 version: {ver!r}")
    return int(m.group(1)), int(m.group(2)), int(m.group(3))


def parse_stable_tag(tag: str) -> tuple[int, int, int]:
    m = STABLE_TAG_RE.fullmatch(tag)
    if not m:
        raise ValueError(f"Invalid stable SemVer tag: {tag!r}")
    return int(m.group(1)), int(m.group(2)), int(m.group(3))


def parse_iso_date(raw: str) -> str:
    if not ISO_DATE_RE.fullmatch(raw):
        raise ValueError(f"Invalid ISO calendar date (expected YYYY-MM-DD): {raw!r}")
    try:
        dt.date.fromisoformat(raw)
    except ValueError as exc:
        raise ValueError(f"Invalid calendar date: {raw!r}") from exc
    return raw


def format_semver(parts: tuple[int, int, int]) -> str:
    return f"{parts[0]}.{parts[1]}.{parts[2]}"


def parse_project_versions_text(text: str, source_label: str) -> tuple[str, int]:
    m_ver = MARKETING_RE.search(text)
    m_build = BUILD_RE.search(text)
    if not m_ver:
        raise ValueError(f"Valid MARKETING_VERSION not found in {source_label}")
    if not m_build:
        raise ValueError(f"CURRENT_PROJECT_VERSION not found in {source_label}")
    return m_ver.group(2), int(m_build.group(2))


def read_project_versions(project_path: str) -> tuple[str, int]:
    with open(project_path, "r", encoding="utf-8") as fh:
        return parse_project_versions_text(fh.read(), project_path)


def read_build_at_ref(ref: str, project_rel: str, cwd: str | None = None) -> int | None:
    proc = subprocess.run(
        ["git", "show", f"{ref}:{project_rel}"],
        cwd=cwd,
        env={k: v for k, v in os.environ.items() if not k.startswith("GIT_")} if cwd else None,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return None
    try:
        _, build = parse_project_versions_text(proc.stdout, f"{ref}:{project_rel}")
        return build
    except ValueError:
        return None


def latest_stable_tag(base_ref: str, cwd: str | None = None) -> str | None:
    out = run_git(["tag", "--merged", base_ref], cwd=cwd, check=False)
    candidates: list[tuple[tuple[int, int, int], str]] = []
    for raw in out.splitlines():
        tag = raw.strip()
        m = STABLE_TAG_RE.match(tag)
        if m:
            candidates.append(((int(m.group(1)), int(m.group(2)), int(m.group(3))), tag))
    if not candidates:
        return None
    candidates.sort(key=lambda item: item[0], reverse=True)
    return candidates[0][1]


def is_latest_stable(
    version: str,
    base_ref: str,
    published_tags: set[str] | None = None,
    cwd: str | None = None,
) -> bool:
    target = parse_semver(version)
    out = run_git(["tag", "--merged", base_ref], cwd=cwd, check=False)
    highest_ver: tuple[int, int, int] | None = None
    for raw in out.splitlines():
        tag = raw.strip()
        m = STABLE_TAG_RE.fullmatch(tag)
        if not m:
            continue
        if published_tags is not None and tag not in published_tags:
            continue
        ver = (int(m.group(1)), int(m.group(2)), int(m.group(3)))
        if highest_ver is None or ver > highest_ver:
            highest_ver = ver
    if highest_ver is None:
        return True
    return target >= highest_ver


def check_branch_sync(base_ref: str, head_ref: str, cwd: str | None = None) -> bool:
    proc = subprocess.run(
        ["git", "merge-base", "--is-ancestor", base_ref, head_ref],
        cwd=cwd,
        env={k: v for k, v in os.environ.items() if not k.startswith("GIT_")} if cwd else None,
        capture_output=True,
        text=True,
        check=False,
    )
    return proc.returncode == 0


def list_releasable_commits(
    base_ref: str, head_ref: str, cwd: str | None = None
) -> list[tuple[str, str, str]]:
    """Return list of (sha, subject, body) for non-merge, non-release-chore commits."""
    out = run_git(
        ["rev-list", "--no-merges", f"{base_ref}..{head_ref}"],
        cwd=cwd,
        check=True,
    )
    commits: list[tuple[str, str, str]] = []
    for sha in out.splitlines():
        sha = sha.strip()
        if not sha:
            continue
        raw = run_git(["log", "-1", "--format=%s%x00%b", sha], cwd=cwd, check=True)
        subject, _, body = raw.partition("\x00")
        subject = subject.strip()
        if RELEASE_CHORE_RE.match(subject):
            continue
        commits.append((sha, subject, body.strip()))
    return commits


def bump_version(current: tuple[int, int, int], kind: str) -> tuple[int, int, int]:
    major, minor, patch = current
    if kind == "major":
        return major + 1, 0, 0
    if kind == "minor":
        return major, minor + 1, 0
    if kind == "patch":
        return major, minor, patch + 1
    raise ValueError(f"Unknown bump kind: {kind!r}")


def compute_next_version(
    base_ref: str,
    head_ref: str,
    project_path: str,
    bump: str = "auto",
    allow_no_changes: bool = False,
    cwd: str | None = None,
) -> str:
    current_str, _ = read_project_versions(project_path)
    current_ver = parse_semver(current_str)
    tag = latest_stable_tag(base_ref, cwd=cwd)
    range_base = tag if tag else base_ref
    commits = list_releasable_commits(range_base, head_ref, cwd=cwd)

    if not commits and not allow_no_changes:
        return "none"

    if tag is None:
        baseline = max(current_ver, (0, 1, 0))
        if bump == "auto":
            return format_semver(baseline)
        return format_semver(bump_version(baseline, bump))

    stable_ver = parse_stable_tag(tag)
    if bump == "auto":
        has_breaking = False
        has_feat = False
        for _, subject, body in commits:
            if BREAKING_SUBJECT_RE.match(subject) or BREAKING_BODY_RE.search(body):
                has_breaking = True
            elif FEAT_RE.match(subject):
                has_feat = True
        if has_breaking:
            chosen = "major" if stable_ver[0] >= 1 else "minor"
        elif has_feat:
            chosen = "minor"
        else:
            chosen = "patch"
    else:
        chosen = bump

    next_ver = bump_version(stable_ver, chosen)
    if current_ver > next_ver:
        next_ver = current_ver
    return format_semver(next_ver)


def sanitize_line(text: str) -> str:
    cleaned = text.strip()
    for old, new in SLOP_REPLACEMENTS:
        cleaned = cleaned.replace(old, new)
    return cleaned


def find_version_section(version: str, text: str) -> re.Match[str] | None:
    pattern = re.compile(
        rf"(^## \[{re.escape(version)}\][^\n]*(?:\n|\Z))(.*?)(?=^## \[|\Z)",
        flags=re.MULTILINE | re.DOTALL,
    )
    return pattern.search(text)


def extract_version_notes(version: str, changelog_path: str) -> str | None:
    parse_semver(version)
    with open(changelog_path, "r", encoding="utf-8") as fh:
        text = fh.read()
    m = find_version_section(version, text)
    if not m:
        return None
    body = m.group(2).strip()
    return body if body else None


def synthesize_notes(commits: list[tuple[str, str, str]]) -> str:
    bullets: list[str] = []
    seen: set[str] = set()
    for _, subject, _ in commits:
        line = sanitize_line(subject)
        if not line or line in seen:
            continue
        seen.add(line)
        bullets.append(f"- {line}")
        if len(bullets) >= 12:
            break
    if not bullets:
        bullets.append("- Maintenance and reliability improvements.")
    return "### Changes\n" + "\n".join(bullets)


def prepare_release(
    version: str,
    release_date: str,
    project_path: str,
    changelog_path: str,
    base_ref: str,
    head_ref: str,
    cwd: str | None = None,
) -> bool:
    """Update project.yml and CHANGELOG.md for version. Returns True if modified."""
    parse_semver(version)
    parse_iso_date(release_date)
    current_ver, current_build = read_project_versions(project_path)

    with open(changelog_path, "r", encoding="utf-8") as fh:
        cl_text = fh.read()

    unreleased_re = re.compile(
        r"(^## \[Unreleased\][^\n]*(?:\n|\Z))(.*?)(?=^## \[|\Z)",
        flags=re.MULTILINE | re.DOTALL,
    )
    m_unrel = unreleased_re.search(cl_text)
    if not m_unrel:
        raise ValueError(f"Missing '## [Unreleased]' section in {changelog_path}")

    unreleased_body = m_unrel.group(2).strip()
    has_unreleased_notes = bool(
        unreleased_body and unreleased_body != "_No unreleased changes yet._"
    )

    existing_match = find_version_section(version, cl_text)
    existing_body = existing_match.group(2).strip() if existing_match else ""
    existing_heading = existing_match.group(1).strip() if existing_match else ""
    heading_date_match = re.fullmatch(
        rf"## \[{re.escape(version)}\] - ([0-9]{{4}}-[0-9]{{2}}-[0-9]{{2}})",
        existing_heading,
        re.ASCII,
    )
    existing_is_dated = False
    if heading_date_match:
        try:
            parse_iso_date(heading_date_match.group(1))
            existing_is_dated = True
        except ValueError:
            existing_is_dated = False

    project_rel = os.path.relpath(project_path, cwd) if cwd else project_path
    tag = latest_stable_tag(base_ref, cwd=cwd)
    base_build = read_build_at_ref(base_ref, project_rel, cwd=cwd) or 0
    tag_build = (read_build_at_ref(tag, project_rel, cwd=cwd) or 0) if tag else 0
    min_released_build = max(base_build, tag_build)

    if (
        current_ver == version
        and existing_match is not None
        and existing_body
        and existing_is_dated
        and current_build > min_released_build
        and not has_unreleased_notes
    ):
        return False

    with open(project_path, "r", encoding="utf-8") as fh:
        proj_text = fh.read()

    new_build = (
        current_build
        if (current_ver == version and current_build > min_released_build)
        else max(current_build, min_released_build) + 1
    )

    proj_updated, n_ver = MARKETING_RE.subn(rf"\g<1>{version}\g<3>", proj_text, count=1)
    if n_ver != 1:
        raise ValueError(f"Failed to update MARKETING_VERSION in {project_path}")
    proj_updated, n_build = BUILD_RE.subn(rf"\g<1>{new_build}\g<3>", proj_updated, count=1)
    if n_build != 1:
        raise ValueError(f"Failed to update CURRENT_PROJECT_VERSION in {project_path}")

    if existing_match is None or not existing_body or has_unreleased_notes or not existing_is_dated:
        if existing_body and has_unreleased_notes:
            release_body = f"{existing_body}\n\n{unreleased_body}"
        elif has_unreleased_notes:
            release_body = unreleased_body
        elif existing_body:
            release_body = existing_body
        else:
            commits = list_releasable_commits(tag or base_ref, head_ref, cwd=cwd)
            release_body = synthesize_notes(commits)

        # Always clear [Unreleased] body first.
        after_unrel = cl_text[m_unrel.end() :].lstrip("\n")
        cleared_cl = cl_text[: m_unrel.start()] + "## [Unreleased]\n"
        if after_unrel:
            cleared_cl += "\n" + after_unrel

        if existing_match is not None:
            # Update pre-existing version heading (empty or prewritten) in place without duplicating it.
            target_match = find_version_section(version, cleared_cl)
            assert target_match is not None
            tail = cleared_cl[target_match.end() :].lstrip("\n")
            replacement = f"## [{version}] - {release_date}\n\n{release_body}\n"
            if tail:
                cl_updated = cleared_cl[: target_match.start()] + replacement + "\n" + tail
            else:
                cl_updated = cleared_cl[: target_match.start()] + replacement
        else:
            m_clean = unreleased_re.search(cleared_cl)
            assert m_clean is not None
            prefix = cleared_cl[: m_clean.start()]
            suffix = cleared_cl[m_clean.end() :].lstrip("\n")
            new_section = (
                f"## [Unreleased]\n\n"
                f"## [{version}] - {release_date}\n\n"
                f"{release_body}\n"
            )
            if suffix:
                cl_updated = prefix + new_section + "\n" + suffix
            else:
                cl_updated = prefix + new_section
    else:
        cl_updated = cl_text

    with open(project_path, "w", encoding="utf-8") as fh:
        fh.write(proj_updated)
    with open(changelog_path, "w", encoding="utf-8") as fh:
        fh.write(cl_updated)
    return True


def run_self_tests() -> None:
    with tempfile.TemporaryDirectory() as td:
        def g(args: list[str]) -> str:
            return run_git(
                ["-c", "core.hooksPath=/dev/null", *args],
                cwd=td,
                check=True,
                clean_env=True,
            )

        g(["init", "-b", "main"])
        assert os.path.isdir(os.path.join(td, ".git")), "temp repo must isolate its own .git"
        g(["config", "user.name", "Test Bot"])
        g(["config", "user.email", "test@example.com"])

        proj = os.path.join(td, "project.yml")
        cl = os.path.join(td, "CHANGELOG.md")

        with open(proj, "w", encoding="utf-8") as fh:
            fh.write(
                'settings:\n  base:\n    MARKETING_VERSION: "0.1.0"\n    CURRENT_PROJECT_VERSION: "1"\n'
            )
        with open(cl, "w", encoding="utf-8") as fh:
            fh.write(
                "# Changelog\n\n## [Unreleased]\n\n### Value\n- Initial native core.\n"
            )
        g(["add", "."])
        g(["commit", "-m", "chore(init): bootstrap repo"])

        g(["checkout", "-b", "develop"])
        with open(os.path.join(td, "feature.txt"), "w", encoding="utf-8") as fh:
            fh.write("v1\n")
        g(["add", "feature.txt"])
        g(["commit", "-m", "feat(core): add five pillar scoring"])

        # 1. Strict SemVer validation rejects leading zeros, whitespace, and non-ASCII digits.
        for bad in ("01.2.3", "1.02.3", "1.2.03", "0.1.0-exp.1", "\u0661.0.0", " 0.1.0 ", "0.1.0\n"):
            try:
                parse_semver(bad)
                raise AssertionError(f"Expected parse_semver to reject {bad!r}")
            except ValueError:
                pass
        for bad_tag in ("v09.0.0", "v0.1.0-exp.1", "0.1.0", "v\u0661.0.0", " v0.1.0 ", "v0.1.0\n"):
            try:
                parse_stable_tag(bad_tag)
                raise AssertionError(f"Expected parse_stable_tag to reject {bad_tag!r}")
            except ValueError:
                pass

        # Commented MARKETING_VERSION / CURRENT_PROJECT_VERSION lines must be ignored by read and --prepare.
        with open(proj, "w", encoding="utf-8") as fh:
            fh.write(
                'settings:\n  base:\n    # MARKETING_VERSION: "9.9.9"\n    # CURRENT_PROJECT_VERSION: "99"\n    MARKETING_VERSION: "0.0.9"\n    CURRENT_PROJECT_VERSION: "1"\n'
            )
        assert read_project_versions(proj) == ("0.0.9", 1)
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.1.0"
        with open(proj, "w", encoding="utf-8") as fh:
            fh.write(
                'settings:\n  base:\n    # MARKETING_VERSION: "9.9.9"\n    # CURRENT_PROJECT_VERSION: "99"\n    MARKETING_VERSION: "0.1.0"\n    CURRENT_PROJECT_VERSION: "1"\n'
            )

        # Invalid tags and prerelease tags must be ignored by latest_stable_tag.
        g(["tag", "-a", "v0.1.0-exp.202612280400", "-m", "exp"])
        g(["tag", "-a", "v09.0.0", "-m", "invalid leading zero"])
        assert latest_stable_tag("main", cwd=td) is None
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.1.0"
        assert is_latest_stable("0.1.0", "main", cwd=td) is True
        assert check_branch_sync("main", "develop", cwd=td) is True

        # 2. Prepare 0.1.0 updates project.yml + CHANGELOG.md and is idempotent.
        changed = prepare_release("0.1.0", "2026-12-28", proj, cl, "main", "develop", cwd=td)
        assert changed is True
        # Verify --prepare updated the real YAML lines, not the commented lines above them.
        with open(proj, "r", encoding="utf-8") as fh:
            proj_after_010 = fh.read()
        assert '# MARKETING_VERSION: "9.9.9"' in proj_after_010
        assert '# CURRENT_PROJECT_VERSION: "99"' in proj_after_010
        assert read_project_versions(proj) == ("0.1.0", 2)
        notes_010 = extract_version_notes("0.1.0", cl)
        assert notes_010 is not None and "Initial native core." in notes_010
        assert prepare_release("0.1.0", "2026-12-28", proj, cl, "main", "develop", cwd=td) is False
        # Verify --prepare updated the real YAML lines, not the commented lines above them.
        with open(proj, "r", encoding="utf-8") as fh:
            proj_after_010 = fh.read()
        assert '# MARKETING_VERSION: "9.9.9"' in proj_after_010
        assert '# CURRENT_PROJECT_VERSION: "99"' in proj_after_010
        assert read_project_versions(proj) == ("0.1.0", 2)

        g(["checkout", "-b", "release/v0.1.0"])
        g(["add", "."])
        g(["commit", "-m", "chore(release): prepare v0.1.0"])
        g(["checkout", "main"])
        g(["merge", "--no-ff", "release/v0.1.0", "-m", "Merge release v0.1.0"])
        g(["tag", "-a", "v0.1.0", "-m", "Release v0.1.0"])

        # 3. Clean back-sync with release-only commit returns 'none' (mutation-tested).
        g(["checkout", "-b", "develop-clean", "main"])
        with open(os.path.join(td, "sync_meta.txt"), "w", encoding="utf-8") as fh:
            fh.write("meta\n")
        g(["add", "sync_meta.txt"])
        g(["commit", "-m", "chore(sync): back-merge release metadata"])
        assert compute_next_version("main", "develop-clean", proj, cwd=td) == "none"

        # 3b. Isolated pre-1.0 breaking fix (no feat: present) bumps minor (0.1.0 -> 0.2.0).
        g(["checkout", "-b", "develop-breaking-fix", "main"])
        with open(os.path.join(td, "break_only.txt"), "w", encoding="utf-8") as fh:
            fh.write("break\n")
        g(["add", "break_only.txt"])
        g(["commit", "-m", "fix(sync)!: breaking fix without feat"])
        assert compute_next_version("main", "develop-breaking-fix", proj, cwd=td) == "0.2.0"

        # 3c. Unsynced develop fails check_branch_sync, and monotonic build avoids reusing build 2.
        g(["checkout", "develop"])
        assert check_branch_sync("main", "develop", cwd=td) is False
        assert read_project_versions(proj) == ("0.1.0", 1)
        with open(os.path.join(td, "fix_unsynced.txt"), "w", encoding="utf-8") as fh:
            fh.write("fix\n")
        g(["add", "fix_unsynced.txt"])
        g(["commit", "-m", "fix(ios): unsynced fix"])
        assert prepare_release("0.1.1", "2026-12-28", proj, cl, "main", "develop", cwd=td) is True
        # Build must exceed stable v0.1.0 build (2), not reuse 2.
        assert read_project_versions(proj) == ("0.1.1", 3)
        g(["checkout", "--", "project.yml", "CHANGELOG.md"])

        # 4. After proper back-sync from main, check_branch_sync passes and fix bumps patch (0.1.1).
        g(["merge", "--no-ff", "main", "-m", "chore(sync): back-merge v0.1.0"])
        assert check_branch_sync("main", "develop", cwd=td) is True
        assert latest_stable_tag("main", cwd=td) == "v0.1.0"
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.1.1"
        assert compute_next_version("main", "develop", proj, bump="major", cwd=td) == "1.0.0"

        # 5. Minor bump on feat: and pre-1.0 breaking stays minor.
        with open(os.path.join(td, "feat2.txt"), "w", encoding="utf-8") as fh:
            fh.write("feat\n")
        g(["add", "feat2.txt"])
        g(["commit", "-m", "feat(coach): add weekly recap"])
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.2.0"

        with open(os.path.join(td, "break.txt"), "w", encoding="utf-8") as fh:
            fh.write("break\n")
        g(["add", "break.txt"])
        g(["commit", "-m", "feat(sync)!: simplify HealthKit payload"])
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.2.0"

        # 6. Prepare 0.2.0 with empty [Unreleased] synthesizes clean notes without clobbering 0.1.0.
        assert prepare_release("0.2.0", "2026-12-29", proj, cl, "main", "develop", cwd=td) is True
        assert read_project_versions(proj) == ("0.2.0", 3)
        notes_020 = extract_version_notes("0.2.0", cl)
        assert notes_020 is not None and "feat(coach): add weekly recap" in notes_020
        assert extract_version_notes("0.1.0", cl) == notes_010

        # 7. Pre-existing empty version heading (mid-file and at EOF without newline) is filled in place.
        with open(cl, "w", encoding="utf-8") as fh:
            fh.write(
                "# Changelog\n\n## [Unreleased]\n\n### Added\n- New bridge.\n\n## [2.0.0]\n\n## [0.1.0] - 2026-12-28\n\n- Old.\n"
            )
        assert prepare_release("2.0.0", "2026-12-30", proj, cl, "main", "develop", cwd=td) is True
        with open(cl, "r", encoding="utf-8") as fh:
            cl_200 = fh.read()
        assert cl_200.count("## [2.0.0]") == 1
        notes_200 = extract_version_notes("2.0.0", cl)
        assert notes_200 is not None and "New bridge." in notes_200

        with open(cl, "w", encoding="utf-8") as fh:
            fh.write("# Changelog\n\n## [Unreleased]\n\n### Fixed\n- EOF fix.\n\n## [0.2.1]")
        assert prepare_release("0.2.1", "2026-12-30", proj, cl, "main", "develop", cwd=td) is True
        with open(cl, "r", encoding="utf-8") as fh:
            cl_eof = fh.read()
        assert cl_eof.count("## [0.2.1]") == 1
        notes_eof = extract_version_notes("0.2.1", cl)
        assert notes_eof is not None and "EOF fix." in notes_eof

        # Build floor check: prewritten notes with stale build below released build still bump build, then become idempotent.
        with open(proj, "w", encoding="utf-8") as fh:
            fh.write(
                'settings:\n  base:\n    MARKETING_VERSION: "0.2.1"\n    CURRENT_PROJECT_VERSION: "1"\n'
            )
        assert prepare_release("0.2.1", "2026-12-30", proj, cl, "main", "develop", cwd=td) is True
        assert read_project_versions(proj) == ("0.2.1", 3)
        assert prepare_release("0.2.1", "2026-12-30", proj, cl, "main", "develop", cwd=td) is False
        assert read_project_versions(proj) == ("0.2.1", 3)

        # Populated [Unreleased] + prewritten [0.2.2] preserves BOTH sets of notes and clears [Unreleased].
        with open(cl, "w", encoding="utf-8") as fh:
            fh.write(
                "# Changelog\n\n## [Unreleased]\n\n- Unreleased addition.\n\n## [0.2.2] - 2026-12-30\n\n- Prewritten note.\n"
            )
        assert prepare_release("0.2.2", "2026-12-30", proj, cl, "main", "develop", cwd=td) is True
        notes_022 = extract_version_notes("0.2.2", cl)
        assert notes_022 is not None and "Prewritten note." in notes_022 and "Unreleased addition." in notes_022
        assert prepare_release("0.2.2", "2026-12-30", proj, cl, "main", "develop", cwd=td) is False

        # Empty [Unreleased] at EOF without trailing newline works cleanly.
        with open(cl, "w", encoding="utf-8") as fh:
            fh.write("# Changelog\n\n## [Unreleased]")
        assert prepare_release("0.2.3", "2026-12-30", proj, cl, "main", "develop", cwd=td) is True
        notes_023 = extract_version_notes("0.2.3", cl)
        assert notes_023 is not None and "feat(coach): add weekly recap" in notes_023

        # Undated or impossible-date version headings are normalized with valid calendar dates; invalid --date rejected.
        for bad_date in ("not-a-date", "2026-02-31", "2026-13-01", "2026-1-1"):
            try:
                prepare_release("0.1.2", bad_date, proj, cl, "main", "develop", cwd=td)
                raise AssertionError(f"Expected prepare_release to reject {bad_date!r}")
            except ValueError:
                pass
        with open(proj, "w", encoding="utf-8") as fh:
            fh.write(
                'settings:\n  base:\n    MARKETING_VERSION: "0.1.2"\n    CURRENT_PROJECT_VERSION: "5"\n'
            )
        with open(cl, "w", encoding="utf-8") as fh:
            fh.write("# Changelog\n\n## [Unreleased]\n\n## [0.1.2] - 2026-02-31\n\n- Impossible date note.\n")
        assert prepare_release("0.1.2", "2026-12-30", proj, cl, "main", "develop", cwd=td) is True
        with open(cl, "r", encoding="utf-8") as fh:
            cl_012 = fh.read()
        assert "## [0.1.2] - 2026-12-30" in cl_012
        assert "2026-02-31" not in cl_012
        notes_012 = extract_version_notes("0.1.2", cl)
        assert notes_012 is not None and "Impossible date note." in notes_012
        assert prepare_release("0.1.2", "2026-12-30", proj, cl, "main", "develop", cwd=td) is False

        # 8. Post-1.0 breaking change bumps major (1.2.3 -> 2.0.0) and is_latest_stable guards downgrades
        # while ignoring unpublished newer tags when published_tags is supplied.
        g(["checkout", "main"])
        g(["tag", "-a", "v1.2.3", "-m", "Release v1.2.3"])
        assert is_latest_stable("0.1.0", "main", cwd=td) is False
        assert is_latest_stable("1.2.3", "main", cwd=td) is True
        assert is_latest_stable("2.0.0", "main", cwd=td) is True
        # v1.2.3 tag exists on main but is NOT published; v0.2.0 must still qualify as latest over published v0.1.0.
        assert is_latest_stable("0.2.0", "main", published_tags={"v0.1.0"}, cwd=td) is True
        assert is_latest_stable("0.2.0", "main", published_tags={"v0.1.0", "v1.2.3"}, cwd=td) is False

        g(["checkout", "develop"])
        with open(os.path.join(td, "major.txt"), "w", encoding="utf-8") as fh:
            fh.write("major\n")
        g(["add", "major.txt"])
        g(["commit", "-m", "refactor(api): remove v1 bridge\n\nBREAKING CHANGE: requires v2 bridge"])
        # Restore project.yml to 1.2.3 so max(current, computed) tests 1.2.3 -> 2.0.0 cleanly.
        with open(proj, "w", encoding="utf-8") as fh:
            fh.write(
                'settings:\n  base:\n    MARKETING_VERSION: "1.2.3"\n    CURRENT_PROJECT_VERSION: "5"\n'
            )
        assert compute_next_version("main", "develop", proj, cwd=td) == "2.0.0"

    print("Release version automation self-tests passed (8/8 suites).")


def main() -> int:
    parser = argparse.ArgumentParser(description="Bio-Coach SemVer and CHANGELOG automation")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--current", action="store_true", help="Print MARKETING_VERSION")
    group.add_argument("--current-build", action="store_true", help="Print CURRENT_PROJECT_VERSION")
    group.add_argument("--latest-stable-tag", action="store_true", help="Print latest stable vX.Y.Z tag")
    group.add_argument("--next-version", action="store_true", help="Compute next SemVer or 'none'")
    group.add_argument("--prepare", metavar="VERSION", help="Stamp project.yml and CHANGELOG.md")
    group.add_argument("--extract-notes", nargs=3, metavar=("VERSION", "CHANGELOG", "OUT_FILE"))
    group.add_argument("--has-changelog-entry", nargs=2, metavar=("VERSION", "CHANGELOG"))
    group.add_argument("--validate-tag", metavar="TAG", help="Validate strict stable SemVer tag vX.Y.Z")
    group.add_argument("--is-latest-stable", metavar="VERSION", help="Print true if VERSION >= latest stable tag")
    group.add_argument("--check-sync", action="store_true", help="Fail if base-ref is not an ancestor of head-ref")
    group.add_argument("--verify", action="store_true", help="Run deterministic self-tests")

    parser.add_argument("--bump", choices=["auto", "patch", "minor", "major"], default="auto")
    parser.add_argument("--base-ref", default="origin/main")
    parser.add_argument("--head-ref", default="HEAD")
    parser.add_argument("--project", default="project.yml")
    parser.add_argument("--changelog", default="CHANGELOG.md")
    parser.add_argument("--date", default=dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d"))
    parser.add_argument("--published-tags-file", default="")
    parser.add_argument("--allow-no-changes", action="store_true")

    args = parser.parse_args()

    if args.verify:
        run_self_tests()
        return 0
    if args.current:
        ver, _ = read_project_versions(args.project)
        print(ver)
        return 0
    if args.current_build:
        _, build = read_project_versions(args.project)
        print(build)
        return 0
    if args.latest_stable_tag:
        print(latest_stable_tag(args.base_ref) or "none")
        return 0
    if args.validate_tag:
        try:
            parse_stable_tag(args.validate_tag)
        except ValueError as exc:
            sys.stderr.write(f"ERROR: {exc}\n")
            return 1
        print(args.validate_tag)
        return 0
    if args.is_latest_stable:
        published_set: set[str] | None = None
        if args.published_tags_file:
            with open(args.published_tags_file, "r", encoding="utf-8") as fh:
                published_set = {line.strip() for line in fh if line.strip()}
        print(
            "true"
            if is_latest_stable(args.is_latest_stable, args.base_ref, published_tags=published_set)
            else "false"
        )
        return 0
    if args.check_sync:
        if not check_branch_sync(args.base_ref, args.head_ref):
            sys.stderr.write(
                f"ERROR: {args.base_ref} is not merged into {args.head_ref}. "
                "Back-sync main into develop before preparing the next release.\n"
            )
            return 1
        print(f"Branch sync verified ({args.base_ref} is an ancestor of {args.head_ref}).")
        return 0
    if args.next_version:
        print(
            compute_next_version(
                base_ref=args.base_ref,
                head_ref=args.head_ref,
                project_path=args.project,
                bump=args.bump,
                allow_no_changes=args.allow_no_changes,
            )
        )
        return 0
    if args.prepare:
        changed = prepare_release(
            version=args.prepare,
            release_date=args.date,
            project_path=args.project,
            changelog_path=args.changelog,
            base_ref=args.base_ref,
            head_ref=args.head_ref,
        )
        if changed:
            print(f"Prepared release {args.prepare} in {args.project} and {args.changelog}.")
        else:
            print(f"Release {args.prepare} already prepared (no-op).")
        return 0
    if args.extract_notes:
        ver, cl_path, out_path = args.extract_notes
        notes = extract_version_notes(ver, cl_path)
        if notes is None:
            sys.stderr.write(f"ERROR: No non-empty CHANGELOG section found for [{ver}] in {cl_path}.\n")
            return 1
        with open(out_path, "w", encoding="utf-8") as fh:
            fh.write(notes + "\n")
        return 0
    if args.has_changelog_entry:
        ver, cl_path = args.has_changelog_entry
        notes = extract_version_notes(ver, cl_path)
        if notes is None:
            sys.stderr.write(f"ERROR: Missing CHANGELOG entry for [{ver}] in {cl_path}.\n")
            return 1
        print(f"CHANGELOG entry for [{ver}] verified.")
        return 0
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
PY
