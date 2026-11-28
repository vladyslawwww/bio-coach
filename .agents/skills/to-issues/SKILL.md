---
name: to-issues
description: Decompose an approved `type:spec` GitHub Issue into small, independently testable vertical-slice issues (`type:slice`, `status:ready`, `agent:claimable`) that even small models can execute safely.
disable-model-invocation: true
---

# To-Issues (Vertical Slice Slicer)

## Rules for Every Slice
- Completable in a single focused session (<= 350 lines touched per file, `size:xs` or `size:s`).
- Thin vertical slice (tracer bullet): includes domain types + deterministic tests + wiring, NOT horizontal "build all models first" layers.
- Lists explicit **Affected Packages**, **Dependencies (`Blocked by #...`)**, **Acceptance Criteria** (checkboxes), and **Verification Command** (`./scripts/check.sh --changed`).
- Links back to the parent spec issue (`Parent Spec: #<spec-number>`).

## Procedure
1. Read the parent spec issue via `gh issue view <N>`.
2. Create ordered slice issues using `gh issue create` with labels `type:slice`, `status:ready`, `agent:claimable`, plus the matching `area:*`, `size:*`, and `priority:*` labels.
3. Post an index comment on the parent spec linking all child slice issues in dependency order.
