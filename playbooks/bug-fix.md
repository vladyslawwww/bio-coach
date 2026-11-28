# Playbook: Bug Fix (Reproduction First)

Never edit production code for a bug before reproducing it deterministically in a failing test.

## Steps

1. **Claim & Read:** Read the `type:bug` GitHub Issue and any prior `<!-- AGENT-HANDOFF -->` comments.
2. **Reproduce First:**
   - Write a minimal failing Swift Testing case in the appropriate `Packages/*/Tests/` target that reproduces the exact bug.
   - Run `./scripts/test.sh <TestName>` and verify it **fails** with the reported symptom.
3. **Root Cause Analysis:** Trace the root cause rather than patching a symptom. Check whether the bug reveals a missing domain invariant or missing lint/arch rule.
4. **Minimal Fix:** Implement the smallest clean fix. Keep diffs surgical.
5. **Verify:** Run `./scripts/check.sh --changed`. Confirm the reproduction test now passes and no regressions were introduced.
6. **Continual Learning Check:** If an agent caused this bug via a repeatable mistake, propose a new `.swiftlint.yml` or `scripts/arch-check.sh` rule using `.agents/skills/retro-learn/SKILL.md`.
