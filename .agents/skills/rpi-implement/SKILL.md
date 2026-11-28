---
name: rpi-implement
description: Dex Horthy / HumanLayer Implement phase. Execute an approved `.agents/artifacts/issue-<N>/plan.md` step-by-step using TDD and deterministic checks, preferably from a fresh context window.
---

# RPI Phase 3: Implement

## Procedure
1. Read `.agents/artifacts/issue-<N>/plan.md` from start to finish without skipping sections.
2. Execute the plan strictly using `.agents/skills/tdd/SKILL.md` (Red -> Green -> Refactor).
3. After each logical step, run targeted tests (`./scripts/test.sh <Filter>`).
4. Before finishing, run `./scripts/check.sh --changed`.
5. If you must pause before finishing all Acceptance Criteria, run `./scripts/issue-handoff.sh pause <N>` so the next agent starts cleanly from your exact commit.
