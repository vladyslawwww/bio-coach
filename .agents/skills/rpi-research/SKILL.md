---
name: rpi-research
description: Dex Horthy / HumanLayer Research phase. Read-only codebase and issue investigation that writes a compact `.agents/artifacts/issue-<N>/research.md` artifact without modifying source code.
---

# RPI Phase 1: Research (read-only)

## Goal
Gather exact facts, existing symbols, file paths, and test patterns for an issue WITHOUT writing or editing any code, preventing assumptions and re-implementations.

## Procedure
1. Read the GitHub Issue and all `<!-- AGENT-HANDOFF -->` comments.
2. Run `./scripts/symbol-check.sh --list` to inspect EVERY existing type, protocol, and helper in the monorepo so you reuse existing building blocks instead of re-implementing them.
3. Read the local `AGENTS.md` in every affected package/app directory and check `docs/decisions/README.md` for relevant ADRs.
4. Inspect existing Swift types, protocols, and test suites related to the issue.
5. Write a concise summary to `.agents/artifacts/issue-<N>/research.md` containing:
   - Existing symbols and helpers to reuse
   - Relevant files and line numbers
   - Invariants, layer boundaries (`monorepo.json`), and relevant ADRs
   - Open questions (if any)
6. Stop before editing source code. Proceed to `rpi-plan` (ideally in a fresh context).
