# Playbook: Autonomous Issue Loop (Single-Slice Agent Execution)

Designed for unattended or small-model agents picking up one GitHub Issue end-to-end without drifting.

## Entry Condition
- Issue has labels `status:ready` and `agent:claimable` (or `status:in-progress` with a `HANDOFF: READY_FOR_PICKUP` comment).
- Issue specifies clear **Acceptance Criteria** and **Affected Packages**.

## Strict Loop
1. **Claim:** Run `./scripts/issue-handoff.sh claim <N>`. Create or checkout branch `issue-<N>-<short-slug>`.
2. **Check Previous State:** If a previous agent paused on this issue, read their `<!-- AGENT-HANDOFF -->` comment and inspect `git log -n 5` on the branch first. Do NOT redo completed work.
3. **Execute One Slice Only:** Follow [feature.md](feature.md) or [bug-fix.md](bug-fix.md). Do not touch files outside the issue's scope.
4. **Hard Stop Conditions (Never Guess):**
   - If Acceptance Criteria contradict [../SCOPE.md](../SCOPE.md) or another open spec, STOP, label `status:blocked`, and post a structured handoff comment stating the exact question.
   - If you hit 3 consecutive failures on the same compiler/test error, STOP and post a `status:blocked` handoff with the exact error output so a stronger model or human can unblock it cleanly.
5. **Verify & Ship:** Run `./scripts/check.sh --changed`. Only open a PR when every deterministic gate is green.
