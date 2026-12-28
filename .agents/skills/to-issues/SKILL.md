---
name: to-issues
description: Decompose an approved `type:spec` GitHub Issue into a feature integration branch (`feat/issue-<N>-<slug>`) and small, independently testable vertical-slice issues (`type:slice`, `status:ready`, `agent:claimable`).
disable-model-invocation: true
---

# To-issues (feature branch and vertical slice slicer)

## Rules for every slice
- Completable in a single focused session (<= 350 lines touched per file, `size:xs` or `size:s`).
- Thin vertical slice (tracer bullet): includes domain types + behavioral tests + wiring, NOT horizontal "build all models first" layers.
- Lists explicit **Affected Packages**, **Target Feature Branch (`feat/issue-<N>-<slug>`)**, **Dependencies (`Blocked by #...`)**, numbered **Acceptance Criteria (`AC-1`, `AC-2`, ...)**, and **Feature Map updates** if UI changes.
- Links back to the parent spec issue (`Parent Spec: #<spec-number>`).

## Procedure
1. Read the parent `type:spec` issue via `gh issue view <N>`.
2. For multi-slice features, create the feature integration branch `feat/issue-<N>-<slug>` from `origin/develop` and push it so all child slice PRs target `feat/issue-<N>-<slug>` (and never merge half-built features into `develop`).
3. Create ordered slice issues using `gh issue create` with labels `type:slice`, `status:ready`, `agent:claimable`, plus matching `area:*`, `size:*`, and `priority:*` labels.
4. Post an index comment on the parent spec linking the feature branch and all child slice issues in dependency order, noting that every slice requires cross-model `review-slice` and the merged feature branch requires independent `uat-feature` before merging into `develop`.
