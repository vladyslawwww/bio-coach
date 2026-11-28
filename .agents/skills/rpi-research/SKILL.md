---
name: rpi-research
description: Dex Horthy / HumanLayer Research phase. Read-only codebase and issue investigation that writes a compact `.agents/artifacts/issue-<N>/research.md` artifact without modifying source code.
---

# RPI Phase 1: Research (Read-Only)

## Goal
Gather exact facts, file paths, types, and test patterns for an issue WITHOUT writing or editing any code, keeping context clean and preventing assumptions.

## Procedure
1. Read the GitHub Issue and all `<!-- AGENT-HANDOFF -->` comments.
2. Read the local `AGENTS.md` in every affected package/app directory.
3. Inspect existing Swift types, protocols, and test suites related to the issue.
4. Write a concise summary to `.agents/artifacts/issue-<N>/research.md` containing:
   - Relevant files and line numbers
   - Existing protocols & invariants to preserve
   - Edge cases & potential layer-boundary traps
   - Open questions (if any)
5. Stop before editing source code. Proceed to `rpi-plan` (ideally in a fresh context).
