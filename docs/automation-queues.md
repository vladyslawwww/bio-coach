# Two-queue automation and continuous release workflow

Bio-Coach separates incoming work into two automated queues so incomplete issues never enter implementation and verified PRs never sit idle.

## Queue 1: Triage (`queue:triage`)

1. `.github/workflows/issue-triage-auto.yml` automatically places every newly opened issue into `queue:triage` unless it already has `status:ready` plus numbered `AC-1..N` and a `Goal`/`Observed` section.
2. A **Tier 1 triage agent** (`.agents/skills/triage-issue/SKILL.md`) drains `queue:triage`:
   - For bugs: attempts deterministic reproduction first.
   - For feature ideas or incomplete issues:
     - **Opened by external contributor:** posts concise, unslopped clarifying questions in GitHub Issue comments and adds `status:needs-info`.
     - **Opened by owner (`vladyslawwww`):** interviews the owner in T3 Code chat (`grill-me`, outcomes and trade-offs ONLY) and publishes a mobile-friendly HTML brief (`publish-brief`) when decisions need comparison.
   - Once complete with numbered `AC-1..N`, promotes the issue to **`queue:implementation`** (`status:ready`, `agent:claimable`, sized `size:xs|s|m`).

## Queue 2: Implementation (`queue:implementation`)

1. An **Issue Orchestrator** (`./scripts/model-router.sh --role issue_orchestrator`) claims the highest-priority `queue:implementation` issue.
2. Delegates slices to cost-matched implementer models (`implement_xs` -> local Mac MLX / free OpenCode -> `gpt-6-luna` -> `claude-sonnet-5-5`), automatically falling back on quota limits.
3. Spawns a **higher/equal-tier, different-lab reviewer** (`./scripts/model-router.sh --role reviewer_and_uat --implementer-model <id>`) to verify code, tests, security, and app flows independently.
4. **Continuous merge:** If an agent is babysitting a PR, it merges immediately into `feat/issue-<N>-<slug>` or `develop` once approved and CI is green.

## Nightly experimental releases and automated stable promotion

- `.github/workflows/nightly-release.yml` runs nightly at 02:00 UTC: merges ready cross-model reviewed PRs into `develop`, derives the upcoming SemVer target from `./scripts/release-version.sh --next-version` (`v0.1.0-exp.*`, then `v0.1.1-exp.*` / `v0.2.0-exp.*` as conventional commits land), attaches verified app archives, and advances the moving `experimental` tag.
- Owner-authenticated scheduled maintenance (and `.github/workflows/promote-stable.yml` when a scoped `RELEASE_TOKEN` secret is configured) checks `origin/main` ancestry sync (`--check-sync`) and prepares `release/vX.Y.Z` PRs from soaked `develop` to `main` using `./scripts/release-version.sh --prepare`, updating `project.yml` (`MARKETING_VERSION` and monotonic `CURRENT_PROJECT_VERSION`) and archiving [CHANGELOG.md](../CHANGELOG.md) `## [Unreleased]` into `## [X.Y.Z] - YYYY-MM-DD`.
- Merging a Release PR into `main` triggers `.github/workflows/release.yml` automatically, resolving tag and draft state separately so partial failures resume cleanly, running `./scripts/check.sh --all`, packaging release archives, pushing `vX.Y.Z`, publishing the GitHub Release with value-first notes, and advancing `stable` / `latest` only for versions `>=` the highest published stable SemVer.
- To run continuous queue-draining on your machine via T3 Code, configure a scheduled task polling `gh issue list --label queue:triage` and `gh issue list --label queue:implementation`.
