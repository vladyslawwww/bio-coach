# ADR-0005: Two-branch GitOps (`main` stable, `develop` experimental) and PR-gated releases

- **Status:** Accepted
- **Date:** 2026-11-28
- **Decided by:** Project owner

## Context
Bio-Coach is built primarily by autonomous coding agents across multiple harnesses while targeting App Store quality and public open-source reliability. Direct commits to `main` or untested batch merges risk breaking release readiness or shipping cross-feature regressions.

## Decision
1. Maintain two protected long-lived branches:
   - `main` (stable, always-releasable source of truth for App Store releases and SemVer tags).
   - `develop` (experimental integration branch where agent feature PRs land and soak before release promotion).
2. Enforce GitHub Repository Rulesets on both `main` and `develop`: no direct pushes, no force-pushes, no branch deletion, mandatory PRs, and mandatory passing CI status checks (`Required CI Gate`, `Enforce PR Metadata, Unslop & Hygiene`, `Check AGENTS.md context budget`).
3. Automate release verification and GitHub Release publishing on SemVer tags (`v*.*.*`) via `.github/workflows/release.yml`.

## Alternatives rejected
- **Direct-to-main trunk without integration soak:** Too risky for multi-agent parallel slices on a native iOS app where cross-feature UI or HealthKit interactions need device/TestFlight soaking.
- **Full GitFlow with long-lived `release/*` branches:** Unnecessary ceremony for a lean open-source Apple repo.

## Consequences
- Every feature PR targets `develop`; promotion to `main` happens via explicit Release PRs.
- Every change has an auditable CI + PR review trail.
