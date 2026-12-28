# GitOps branching, PR review, and release workflow

Bio-Coach follows a two-track GitOps model tailored for an agent-built, open-source Apple App Store project.

## Branches and protection

| Branch | Role | Who merges | Protection rules |
| --- | --- | --- | --- |
| `main` | **Stable release branch.** Always releasable to TestFlight External / App Store and portfolio-ready. | Maintainer via reviewed Release PR from `develop` (or urgent `hotfix/*` PR). | Direct push blocked, force-push blocked, deletion blocked, required CI + PR Guard + Context Budget checks green. |
| `develop` | **Experimental / integration branch.** Rolling soak branch for agent vertical-slice PRs and TestFlight Internal builds. | Reviewed PRs from `issue-<N>-<slug>` or `exp/<slug>`. | Direct push blocked, force-push blocked, deletion blocked, required CI + PR Guard + Context Budget checks green. |
| `feat/issue-<N>-<slug>` | Feature integration branch created from `develop` for multi-slice specs. | Feature Coordinator after all child slices pass cross-model review; merges to `develop` only after independent UAT (`uat-feature`). | CI green + independent UAT proof. |
| `slice/issue-<M>-<slug>` | Short-lived vertical-slice work branch created from `feat/issue-<N>-<slug>` (or `develop` for single-slice fixes). | Cross-model zero-trust reviewer (`review-slice`) after CI + AC checks pass; deleted after merge. | Local `lefthook` + cross-model PR review. |
| `exp/<slug>` | Optional spike/prototype branch created from `develop` for risky experiments. | Promoted via clean vertical-slice PR or discarded. | Local `lefthook`. |
| `hotfix/<slug>` | Emergency fix branched from `main`, merged to `main` and back-merged into `develop`. | Reviewed PR. | Required CI green. |

## Standard delivery cycle

1. **Scope and slice:** Create a `type:spec` issue, slice it into `type:slice` issues (`status:ready`, `agent:claimable`).
2. **Branch from `develop`:** Agents claim an issue (`./scripts/issue-handoff.sh claim <N>`), branch `issue-<N>-<slug>` off `develop`, and commit atomic green slices.
3. **PR to `develop`:** Open a PR targeting `develop` with `Closes #<N>`, mandatory AC proof table, and Hit every surface checklist. All CI jobs (static/monorepo DAG/symbol check/metrics/formal verify, Swift 6 lint/typecheck/tests/perf/mutation/XcodeGen, PR Guard, Context Budget) must pass, and review threads must be resolved.
4. **Soak on `develop`:** Verify integrated behavior on iOS Simulator (`./scripts/verify-ios-app.sh`) or TestFlight Internal.
5. **Promote `develop` -> `main` (automated Release PR):** Owner-authenticated scheduled maintenance (and `.github/workflows/promote-stable.yml` when a scoped `RELEASE_TOKEN` secret is configured) checks `origin/main` ancestry sync (`--check-sync`), computes the next SemVer via `./scripts/release-version.sh --next-version`, runs `--prepare <ver>` to stamp `project.yml` (`MARKETING_VERSION` + monotonic `CURRENT_PROJECT_VERSION`) and archive `CHANGELOG.md` `## [Unreleased]` into `## [<ver>] - YYYY-MM-DD`, and opens a `release/v<ver>` PR to `main` after `develop` soaks into `experimental`.
6. **Auto-tag, publish, and back-sync:** Merging `release/v<ver>` into `main` triggers `.github/workflows/release.yml` automatically, which checks tag and publication state separately (resuming partial failures or drafts cleanly), verifies `./scripts/check.sh --all`, packages release app archives, pushes annotated tag `v<ver>`, publishes the GitHub Release with value-first notes from `CHANGELOG.md`, and advances moving `stable` and `latest` tags only for versions `>=` the highest published stable SemVer. Sync `main` back to `develop` via a merge PR so `develop` inherits the released version baseline and fresh `[Unreleased]` section.
