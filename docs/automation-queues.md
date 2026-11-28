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
3. Spawns a **higher/equal-tier, different-lab reviewer** (`./scripts/model-router.sh --role reviewer_and_uat --implementer-model <id>`) running `review-slice`, and for multi-slice features runs independent `uat-feature` across `specs/feature-map.json`.
4. **Continuous merge:** If an agent is babysitting a PR, it merges immediately into `feat/issue-<N>-<slug>` or `develop` once approved and CI is green.

## Nightly merge and SemVer release cycle

- `.github/workflows/nightly-release.yml` runs nightly at 02:00 UTC: merges any remaining clean, CI-green PRs into `develop`, updates value-first notes, cuts `v0.1.0-exp.YYYYMMDD`, and advances the moving `experimental` tag.
- Stable Release PRs (`develop` -> `main`) update [CHANGELOG.md](../CHANGELOG.md) (value-first, human-readable) and cut `v0.1.0`, `v0.1.1`, ... on `main`. `.github/workflows/release.yml` verifies the full pyramid and advances both `stable` and `latest` tags.
- To run continuous queue-draining on your machine via T3 Code, configure a scheduled task polling `gh issue list --label queue:triage` and `gh issue list --label queue:implementation`.
