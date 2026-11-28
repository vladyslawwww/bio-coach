# Playbook: Verify and ship PR

1. **Sequence atomic commits:** Commit one logical, verifiable change at a time as each Acceptance Criterion turns green. Never lump unrelated edits into one giant commit.
2. **Self-review diff:** Run `git status` and `git diff --stat`. Strip debug statements, dead code, low-value narration comments, speculative helpers, and accidental edits.
3. **Unslop all prose:** Run `.agents/skills/unslop/SKILL.md` on commit messages, PR body, docs, and walkthroughs, then verify with `./scripts/unslop-check.sh --repo`.
4. **Confirm no generated files:** Ensure no `*.xcodeproj` or `.agents/artifacts/` files are tracked.
5. **Run verification gates:**
   - Run `./scripts/check.sh --changed` (or `./scripts/check.sh --all` when touching core domain, analytics, sync, privacy, `Package.swift`, `project.yml`, or scripts so mutation testing runs).
   - Verify every numbered Acceptance Criterion (`AC-1`, `AC-2`, ...) in the linked issue has passing proof.
6. **Walk Hit every surface:** Mark every surface as handled or `N/A (reason)`.
7. **Commit and push:** Use unslopped Conventional Commits (`feat(analytics): ...`, `fix(sync): ...`) <= 72 chars. Let `lefthook` run; never pass `--no-verify`.
8. **Open PR and update issue:**
   - Fill out `.github/pull_request_template.md` completely with `Closes #<N>` and the AC proof table.
   - Run `./scripts/issue-handoff.sh review <N> <pr-url>` to mark the issue `status:in-review`.
