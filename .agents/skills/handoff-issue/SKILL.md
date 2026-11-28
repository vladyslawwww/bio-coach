---
name: handoff-issue
description: Post a deterministic, machine-readable `<!-- AGENT-HANDOFF -->` checkpoint on a GitHub Issue so any other agent (including smaller models) can resume work with zero lost context.
---

# Handoff Issue (Shared-Memory Checkpoint)

## When to Use
- Pausing mid-issue (context getting large, time/token limit, or phase boundary between Research/Plan/Implement).
- Hitting a hard blocker (ambiguous spec, 3 consecutive failures on the same error).
- Submitting a PR for review.

## Procedure
1. Commit or push your WIP branch cleanly (only if `./scripts/format.sh --check` and `./scripts/arch-check.sh` pass; if blocked on failing tests, push to the feature branch and note the exact failing test command).
2. Run the deterministic CLI:
   ```bash
   ./scripts/issue-handoff.sh pause <issue-number> \
     --summary "What was completed" \
     --next "Exact next concrete step for the incoming agent" \
     --files "path/to/file1.swift,path/to/file2.swift"
   ```
   Or for blockers:
   ```bash
   ./scripts/issue-handoff.sh block <issue-number> --reason "Exact question or failing error"
   ```
3. Never leave undocumented WIP state in a local branch without posting a handoff comment.
