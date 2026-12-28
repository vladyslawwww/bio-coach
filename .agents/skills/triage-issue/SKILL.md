---
name: triage-issue
description: Drain Queue 1 (`queue:triage`). Reproduce bugs, verify SCOPE.md fit, ask clarifying questions (in GitHub comments for external users or in chat for the owner), and promote complete issues to `queue:implementation`.
---

# Triage issue (Queue 1 -> Queue 2)

## Procedure

1. List open triage issues:
   ```bash
   gh issue list --label "queue:triage" --state open
   ```
2. Check author and completeness:
   - Validate against `SCOPE.md` and `GLOSSARY.md`.
   - For `type:bug`: attempt deterministic reproduction in a failing local test first.
   - Check if numbered Acceptance Criteria (`AC-1`, `AC-2`, ...), affected packages, and reverse states are explicit.
3. If details or outcome trade-offs are missing:
   - **External contributor:** post concise, unslopped questions in the GitHub Issue comments and add `status:needs-info`.
   - **Owner (`vladyslawwww`):** run `grill-me` in chat (outcomes and trade-offs ONLY, never implementation details). For complex comparisons, publish a mobile-friendly HTML brief via `publish-brief`.
4. Once complete: update the issue with crisp `AC-1..N`, size label (`size:xs`, `size:s`, `size:m`), area label, remove `queue:triage` / `status:needs-info`, and add `queue:implementation`, `status:ready`, `agent:claimable`.
