---
name: rpi-plan
description: Dex Horthy / HumanLayer Plan phase. Turn `.agents/artifacts/issue-<N>/research.md` and the GitHub Issue into an explicit, step-by-step, TDD-ordered `.agents/artifacts/issue-<N>/plan.md`.
---

# RPI Phase 2: Plan

## Procedure
1. Read `.agents/artifacts/issue-<N>/research.md` and the GitHub Issue Acceptance Criteria completely.
2. Write `.agents/artifacts/issue-<N>/plan.md` with:
   - Exact files to create/edit (respecting the `AGENTS.md` dependency DAG)
   - Ordered TDD test cases to write FIRST (happy path, invalid input, reverse state, concurrency/edge cases)
   - Minimal production code changes
   - **Hit Every Surface** table (mark each surface `Applies` with action or `N/A` with reason)
   - Exact verification commands (`./scripts/test.sh ...`, `./scripts/check.sh --changed`)
3. Do not start coding until the plan covers every Acceptance Criterion with zero ambiguity.
