# ADR-0011: Automated Semantic Versioning and stable `main` promotion

- **Status:** Accepted
- **Date:** 2026-12-28
- **Decided by:** Project owner

## Context
Bio-Coach cut experimental builds from `develop`, but `project.yml` stayed pinned at `0.1.0` and no Release PR promoted soaked `develop` commits to `main`. Manual version edits and manual `develop` to `main` PRs created drift and kept `stable` / `latest` tags missing.

## Decision
1. **Deterministic SemVer engine (`scripts/release-version.sh`):** Compute the next SemVer version from the latest stable `vX.Y.Z` tag reachable from `main` plus non-merge conventional commits (`0.1.0` initial floor, `feat:` -> minor, `fix:`/other -> patch, pre-1.0 breaking -> minor, >=1.0 breaking -> major). Ignore prerelease tags (`v*-exp.*`) and `chore(release|sync):` commits. Wire `--verify` self-tests into `scripts/check.sh` and CI.
2. **Advancing experimental tags:** `.github/workflows/nightly-release.yml` derives its prerelease base version from `scripts/release-version.sh --next-version`, so experimental tags advance (`v0.1.1-exp.*`, `v0.2.0-exp.*`) once a stable release ships.
3. **Automated stable promotion and back-sync:** `.github/workflows/promote-stable.yml` (weekly Sunday 04:00 UTC + `workflow_dispatch`) and scheduled agent maintenance prepare signed `release/vX.Y.Z` PRs from soaked `develop` to `main`, stamping `project.yml` (`MARKETING_VERSION` + monotonic `CURRENT_PROJECT_VERSION`) and promoting `CHANGELOG.md` `## [Unreleased]` into `## [X.Y.Z] - YYYY-MM-DD`.
4. **Automatic stable tagging on `main` merge:** `.github/workflows/release.yml` runs on `push` to `main` (and manual `v*.*.*` tags excluding `*-*`). When `project.yml` carries an untagged `MARKETING_VERSION` with a matching `CHANGELOG.md` entry, it runs `./scripts/check.sh --all`, packages verified release archives, pushes `vX.Y.Z`, publishes the latest GitHub Release with value-first notes, and advances `stable` and `latest`.
5. **Release PR commit guard:** `.github/workflows/pr-guard.yml` checks only new non-merge commits beyond `origin/develop` when a `main`-targeted PR descends from `origin/develop`, preventing historical GitHub merge/squash commits from blocking stable promotion while keeping strict checks on hotfixes.

## Alternatives rejected
- **Manual version bumps and ad-hoc Release PRs:** Proven to stall at `0.1.0` with zero promotions to `main`.
- **Direct bot pushes bypassing PR protection on `main`:** Violates ADR-0005 GitHub Ruleset enforcement and removes the pre-merge CI audit trail.

## Consequences
- Stable promotions use merge commits (`release/vX.Y.Z` -> `main`) followed by a `main` -> `develop` metadata sync PR so git ancestry stays clean and `develop` starts fresh `[Unreleased]` notes.
- If `RELEASE_TOKEN` is not set in repository secrets, GitHub Actions-opened PRs still rely on owner-authenticated agent maintenance or a manual trigger to run required PR checks; the scheduled maintenance prompt handles end-to-end promotion and cross-lab review automatically.
