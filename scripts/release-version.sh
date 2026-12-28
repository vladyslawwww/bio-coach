#!/usr/bin/env bash
# Deterministic Semantic Versioning, build number, and CHANGELOG automation.
# Computes next SemVer from stable vX.Y.Z tags + conventional commits, updates
# project.yml and CHANGELOG.md idempotently, extracts version release notes,
# and includes a self-contained --verify test suite.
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

SEMVER_RE = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
STABLE_TAG_RE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
MARKETING_RE = re.compile(r'(MARKETING_VERSION:\s*")(\d+\.\d+\.\d+)(")')
BUILD_RE = re.compile(r'(CURRENT_PROJECT_VERSION:\s*")(\d+)(")')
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
    m = SEMVER_RE.match(ver.strip())
    if not m:
        raise ValueError(f"Invalid SemVer version: {ver!r}")
    return int(m.group(1)), int(m.group(2)), int(m.group(3))


def format_semver(parts: tuple[int, int, int]) -> str:
    return f"{parts[0]}.{parts[1]}.{parts[2]}"


def read_project_versions(project_path: str) -> tuple[str, int]:
    with open(project_path, "r", encoding="utf-8") as fh:
        text = fh.read()
    m_ver = MARKETING_RE.search(text)
    m_build = BUILD_RE.search(text)
    if not m_ver:
        raise ValueError(f"MARKETING_VERSION not found in {project_path}")
    if not m_build:
        raise ValueError(f"CURRENT_PROJECT_VERSION not found in {project_path}")
    return m_ver.group(2), int(m_build.group(2))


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
        if bump == "auto":
            return format_semver(current_ver)
        return format_semver(bump_version(current_ver, bump))

    stable_ver = parse_semver(tag[1:])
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


def extract_version_notes(version: str, changelog_path: str) -> str | None:
    with open(changelog_path, "r", encoding="utf-8") as fh:
        text = fh.read()
    pattern = re.compile(
        rf"^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## \[|\Z)",
        flags=re.MULTILINE | re.DOTALL,
    )
    m = pattern.search(text)
    if not m:
        return None
    body = m.group(1).strip()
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
    current_ver, current_build = read_project_versions(project_path)
    existing_notes = extract_version_notes(version, changelog_path)
    if current_ver == version and existing_notes is not None:
        return False

    with open(project_path, "r", encoding="utf-8") as fh:
        proj_text = fh.read()

    new_build = current_build + 1
    proj_updated, n_ver = MARKETING_RE.subn(rf"\g<1>{version}\g<3>", proj_text, count=1)
    if n_ver != 1:
        raise ValueError(f"Failed to update MARKETING_VERSION in {project_path}")
    proj_updated, n_build = BUILD_RE.subn(rf"\g<1>{new_build}\g<3>", proj_updated, count=1)
    if n_build != 1:
        raise ValueError(f"Failed to update CURRENT_PROJECT_VERSION in {project_path}")

    with open(changelog_path, "r", encoding="utf-8") as fh:
        cl_text = fh.read()

    unreleased_re = re.compile(
        r"(^## \[Unreleased\][^\n]*\n)(.*?)(?=^## \[|\Z)",
        flags=re.MULTILINE | re.DOTALL,
    )
    m_unrel = unreleased_re.search(cl_text)
    if not m_unrel:
        raise ValueError(f"Missing '## [Unreleased]' section in {changelog_path}")

    if existing_notes is None:
        unreleased_body = m_unrel.group(2).strip()
        if not unreleased_body or unreleased_body == "_No unreleased changes yet._":
            tag = latest_stable_tag(base_ref, cwd=cwd)
            commits = list_releasable_commits(tag or base_ref, head_ref, cwd=cwd)
            release_body = synthesize_notes(commits)
        else:
            release_body = unreleased_body

        prefix = cl_text[: m_unrel.start()]
        suffix = cl_text[m_unrel.end() :].lstrip("\n")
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
            return run_git(["-c", "core.hooksPath=/dev/null", *args], cwd=td, check=True, clean_env=True)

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

        # 1. Initial release with no prior stable tag -> 0.1.0
        assert latest_stable_tag("main", cwd=td) is None
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.1.0"

        # Prerelease tags must be ignored by latest_stable_tag.
        g(["tag", "-a", "v0.1.0-exp.202612280400", "-m", "exp"])
        assert latest_stable_tag("main", cwd=td) is None

        # 2. Prepare 0.1.0 updates project.yml + CHANGELOG.md and is idempotent.
        changed = prepare_release("0.1.0", "2026-12-28", proj, cl, "main", "develop", cwd=td)
        assert changed is True
        assert read_project_versions(proj) == ("0.1.0", 2)
        notes_010 = extract_version_notes("0.1.0", cl)
        assert notes_010 is not None and "Initial native core." in notes_010
        assert prepare_release("0.1.0", "2026-12-28", proj, cl, "main", "develop", cwd=td) is False
        assert read_project_versions(proj) == ("0.1.0", 2)

        g(["add", "."])
        g(["commit", "-m", "chore(release): prepare v0.1.0"])
        g(["checkout", "main"])
        g(["merge", "--no-ff", "develop", "-m", "Merge release v0.1.0"])
        g(["tag", "-a", "v0.1.0", "-m", "Release v0.1.0"])

        # 3. No releasable commits after v0.1.0 -> none
        g(["checkout", "develop"])
        g(["merge", "--ff-only", "main"])
        assert latest_stable_tag("main", cwd=td) == "v0.1.0"
        assert compute_next_version("main", "develop", proj, cwd=td) == "none"

        # Pure release chore commit does not trigger a release.
        with open(os.path.join(td, "sync.txt"), "w", encoding="utf-8") as fh:
            fh.write("sync\n")
        g(["add", "sync.txt"])
        g(["commit", "-m", "chore(sync): back-merge release metadata"])
        assert compute_next_version("main", "develop", proj, cwd=td) == "none"

        # 4. Patch bump on fix:
        with open(os.path.join(td, "fix.txt"), "w", encoding="utf-8") as fh:
            fh.write("fix\n")
        g(["add", "fix.txt"])
        g(["commit", "-m", "fix(ios): prevent timer drift"])
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.1.1"
        assert compute_next_version("main", "develop", proj, bump="major", cwd=td) == "1.0.0"

        # 5. Minor bump on feat:
        with open(os.path.join(td, "feat2.txt"), "w", encoding="utf-8") as fh:
            fh.write("feat\n")
        g(["add", "feat2.txt"])
        g(["commit", "-m", "feat(coach): add weekly recap"])
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.2.0"

        # 6. Pre-1.0 breaking change stays minor (0.2.0, not 1.0.0)
        with open(os.path.join(td, "break.txt"), "w", encoding="utf-8") as fh:
            fh.write("break\n")
        g(["add", "break.txt"])
        g(["commit", "-m", "feat(sync)!: simplify HealthKit payload"])
        assert compute_next_version("main", "develop", proj, cwd=td) == "0.2.0"

        # 7. Prepare 0.2.0 with empty [Unreleased] synthesizes clean notes without clobbering 0.1.0.
        assert prepare_release("0.2.0", "2026-12-29", proj, cl, "main", "develop", cwd=td) is True
        assert read_project_versions(proj) == ("0.2.0", 3)
        notes_020 = extract_version_notes("0.2.0", cl)
        assert notes_020 is not None and "feat(coach): add weekly recap" in notes_020
        assert extract_version_notes("0.1.0", cl) == notes_010

        # 8. Post-1.0 breaking change bumps major (1.2.3 -> 2.0.0)
        g(["checkout", "main"])
        g(["tag", "-a", "v1.2.3", "-m", "Release v1.2.3"])
        g(["checkout", "develop"])
        with open(os.path.join(td, "major.txt"), "w", encoding="utf-8") as fh:
            fh.write("major\n")
        g(["add", "major.txt"])
        g(["commit", "-m", "refactor(api): remove v1 bridge\n\nBREAKING CHANGE: requires v2 bridge"])
        assert compute_next_version("main", "develop", proj, cwd=td) == "2.0.0"

    print("Release version automation self-tests passed (8/8 scenarios).")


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
    group.add_argument("--verify", action="store_true", help="Run deterministic self-tests")

    parser.add_argument("--bump", choices=["auto", "patch", "minor", "major"], default="auto")
    parser.add_argument("--base-ref", default="origin/main")
    parser.add_argument("--head-ref", default="HEAD")
    parser.add_argument("--project", default="project.yml")
    parser.add_argument("--changelog", default="CHANGELOG.md")
    parser.add_argument("--date", default=dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d"))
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
