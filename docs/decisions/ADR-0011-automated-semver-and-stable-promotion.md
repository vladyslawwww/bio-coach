# ADR-0011: Automated Semantic Versioning and stable `main` promotion

- **Status:** Accepted
- **Date:** 2026-12-28
- **Decided by:** Project owner

## Context
Bio-Coach cut experimental builds from `develop`, but `project.yml` stayed pinned at `0.1.0` and no Release PR promoted soaked `develop` commits to `main`. Manual version edits and manual `develop` to `main` PRs created drift and kept `stable` / `latest` tags missing.

## Decision
1. **Deterministic SemVer engine (`scripts/release-version.sh`):** Enforce strict ASCII SemVer 2.0.0 (rejecting leading zeros and non-ASCII digits), compute the next version from the latest stable `vX.Y.Z` tag on `main` plus non-merge conventional commits (`0.1.0` floor, `feat:` -> minor, `fix:`/other -> patch, pre-1.0 breaking -> minor, >=1.0 breaking -> major), compute monotonic `CURRENT_PROJECT_VERSION` above both working and stable builds, fill pre-existing empty changelog headings in place, check `main` -> `develop` ancestry sync, and verify monotonic stable ordering. Wire `--verify` self-tests into `scripts/check.sh` and CI.
2. **Advancing experimental tags:** `.github/workflows/nightly-release.yml` derives its prerelease base version from `scripts/release-version.sh --next-version`, so experimental tags advance (`v0.1.1-exp.*`, `v0.2.0-exp.*`) once a stable release ships.
3. **Automated stable promotion and back-sync:** `.github/workflows/promote-stable.yml` (Sundays 04:00 UTC + `workflow_dispatch`) requires a configured scoped `RELEASE_TOKEN` secret (GitHub App or fine-grained PAT with `contents:write` and `pull-requests:write`) before pushing branches or opening `release/vX.Y.Z` PRs, because the repository's Actions policy disables `GITHUB_TOKEN` PR creation and `GITHUB_TOKEN` pushes suppress downstream CI/release workflows. Without `RELEASE_TOKEN`, scheduled promotion logs a clean skip and owner-authenticated scheduled agent maintenance executes end-to-end promotion, cross-lab review, merge, and `main` -> `develop` back-sync.
4. **Resumable, monotonic stable publishing on `main` merge:** `.github/workflows/release.yml` runs on `push` to `main` and manual `v*.*.*` tags (excluding `*-*`). It resolves tag and publication state separately so partial failures (tag pushed or draft left behind) resume cleanly, runs `./scripts/check.sh --all`, packages verified release archives, publishes non-draft releases, and advances `stable`, `latest`, and GitHub's Latest badge only when the version is `>=` the highest stable SemVer on `main`.
5. **Scoped Release PR commit guard:** `.github/workflows/pr-guard.yml` keeps full commit validation on all ordinary PRs and hotfixes. Only `develop` or `release/v*` PRs targeting `main` enumerate non-merge commits excluding commits already reachable from both `origin/main` and `origin/develop` (`git rev-list --no-merges HEAD ^origin/main ^origin/develop`), so commits accepted onto `develop` are not re-failed even if `main` and `develop` diverge.

## Alternatives rejected
- **Fallback to `GITHUB_TOKEN` in `promote-stable.yml`:** Fails under `can_approve_pull_request_reviews: false` and leaves orphaned branches or un-triggered CI checks.
- **Direct bot pushes bypassing PR protection on `main`:** Violates ADR-0005 GitHub Ruleset enforcement and removes the pre-merge CI audit trail.

## Consequences
- Stable promotions use merge commits (`release/vX.Y.Z` -> `main`) followed by a `main` -> `develop` back-sync PR, verified by `--check-sync` before the next release is prepared.
- Replaying an older stable tag verifies and republishes assets without downgrading `stable`, `latest`, or GitHub's Latest release pointer.
