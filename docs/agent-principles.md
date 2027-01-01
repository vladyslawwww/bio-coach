# Spindle engineering principles

Every agent and human contributor works by these non-negotiable principles. Never take the easiest shortcut when a cleaner long-term design exists.

1. **Prove it works, never assume it works.** A green compile is not proof. Write a failing behavioral test first, watch it fail, implement the minimal fix, run `./scripts/check.sh --changed`, and for UI work click through the running app on the iOS Simulator (`docs/app-verification.md`).
2. **Care about maintainability over time (no lazy shortcuts).**
   - Fix root causes instead of adding bandaid wrappers or silent fallbacks.
   - Subtract before adding: delete dead code, collapse one-caller pass-through wrappers, and when something is rebuilt, switch every caller and delete the old version in the same PR.
   - Never silence SwiftLint with `swiftlint:disable:all` or unreasoned disables, and never leave bare `TODO` comments without a linked GitHub Issue (`// TODO(#N): ...`).
   - Keep the cognitive complexity of each function and copy-paste duplication inside `./scripts/code-metrics.sh` budgets. Split a file because the parts are separate ideas, never to satisfy a number.
3. **Keep pure logic pure and acyclic.** All scoring, correlation, ROI, validation, and deduplication logic belongs in pure SwiftPM packages declared in `monorepo.json` with zero circular imports (`./scripts/arch-check.sh`).
4. **Minimal, reversible diffs and frequent atomic commits.** Solve the exact issue assigned. Commit one logical, green change at a time. Every user action must have a reverse state (undo, edit, or delete).
5. **No silent failures.** Never swallow errors with `try?` or empty `catch {}` blocks. Propagate typed `Sendable` errors or render an explicit recoverable UI state.
6. **ADHD-first UX constraint.** Every primary capture flow (logging a set with RIR/MMC/tension, mood check-in, starting a Minimum Viable Session) must finish in 2 taps or fewer with zero guilt-inducing copy.
7. **Encode repeated mistakes mechanically (Trust Pyramid).** If an agent makes the same mistake twice or hits environment friction, log it via `./scripts/harness-feedback.sh` and push the fix down into Layer 1 (compiler, `monorepo.json`, SwiftLint, hooks) or Layer 2 (property, formal, or mutation tests) instead of adding prose to `AGENTS.md`. When a check itself pushes you to a worse option, fix the check.
8. **Small context, clean handoffs.** Keep files under 350 lines, functions under 45 lines, and `AGENTS.md` files inside `.agents/context-budget.json`. Always serialize progress to the GitHub Issue via `./scripts/issue-handoff.sh`.
