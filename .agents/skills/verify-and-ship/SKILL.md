---
name: verify-and-ship
description: Poteto + T3 Code verification-first shipping workflow. Strips slop, runs deterministic checks, walks Hit Every Surface, opens a clean PR, and updates the linked GitHub Issue.
---

# Verify and Ship

## Procedure
1. Follow `playbooks/shipping.md` step by step.
2. Inspect `git diff` line by line: remove debug code, dead helpers, unrequested refactors, and oversized functions.
3. Run `./scripts/check.sh --changed` (or `--all` if `Package.swift`, `project.yml`, or scripts changed).
4. Push the branch and open a PR using `.github/pull_request_template.md` with `Closes #<issue-number>` and every applicable surface checked.
5. Update the GitHub Issue state:
   ```bash
   ./scripts/issue-handoff.sh review <issue-number> <pr-url>
   ```
