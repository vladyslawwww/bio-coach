# Playbook: Feature Vertical Slice

Use this playbook for any `type:slice` feature issue.

## Steps

1. **Read Context (No Code Yet):**
   - Read the GitHub Issue body and every `<!-- AGENT-HANDOFF -->` comment.
   - Read [../SCOPE.md](../SCOPE.md), [../GLOSSARY.md](../GLOSSARY.md), and the local `AGENTS.md` in every package you plan to touch.
2. **Research (`.agents/skills/rpi-research`):**
   - Inspect existing types, protocols, and tests. Write `.agents/artifacts/issue-<N>/research.md`.
3. **Plan (`.agents/skills/rpi-plan`):**
   - Write `.agents/artifacts/issue-<N>/plan.md` with exact files to edit, test cases to write first, and which surfaces in the **Hit Every Surface** checklist apply.
4. **TDD Implementation (`.agents/skills/tdd`):**
   - Write failing Swift Testing cases covering happy path, edge cases, validation errors, and reverse states (edit/undo/delete).
   - Run `./scripts/test.sh <TestFilter>` to confirm the new tests fail for the right reason.
   - Write the minimal Swift 6 implementation to turn them green.
5. **Prove It Works:**
   - Run `./scripts/check.sh --changed`.
   - If `project.yml` changed, run `./scripts/gen-xcode.sh` and `./scripts/check.sh --all`.
6. **Ship or Handoff:**
   - Follow [shipping.md](shipping.md) or post a checkpoint via `./scripts/issue-handoff.sh pause <N>`.
