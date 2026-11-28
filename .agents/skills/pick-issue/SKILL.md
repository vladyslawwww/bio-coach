---
name: pick-issue
description: Multi-agent coordination skill to select and claim the highest-priority ready GitHub Issue, read any prior agent handoff checkpoints, and set up the working branch cleanly.
---

# Pick Issue (Multi-Agent Claim & Resume)

## Procedure
1. Find claimable work:
   ```bash
   gh issue list --label "status:ready" --label "agent:claimable" --state open
   ```
   Or inspect paused handoffs labeled `status:in-progress` with `HANDOFF: READY_FOR_PICKUP`.
2. Read the issue body, dependencies (`Blocked by`), and all comments, especially the latest `<!-- AGENT-HANDOFF -->` block.
3. Verify no unresolved blocker exists.
4. Claim the issue deterministically:
   ```bash
   ./scripts/issue-handoff.sh claim <issue-number>
   ```
5. Check out the branch noted in the handoff (or create `issue-<N>-<slug>` from `main`).
6. Follow `playbooks/autonomous-slice.md`.
