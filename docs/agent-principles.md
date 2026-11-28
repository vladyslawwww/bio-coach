# Bio-Coach Engineering Principles

Every agent and human contributor works by these non-negotiable principles:

1. **Prove It Works, Never Assume It Works.** A green build is not proof. Write a failing test first (reproduction or behavioral test), watch it fail, implement the minimal fix, and run `./scripts/check.sh --changed`.
2. **Keep Pure Logic Pure.** All scoring, correlation, ROI, validation, and deduplication logic belongs in `BioCoachDomain`, `BioCoachAnalytics`, or pure services inside `BioCoachSync`/`BioCoachCoach` so `swift test` runs in under 2 seconds on macOS without an iOS Simulator.
3. **Minimal, Reversible Diffs.** Solve the exact issue assigned. Do not refactor unrelated files or introduce speculative abstractions. Every user action must have a reverse state (undo, edit, or delete).
4. **No Silent Failures.** Never swallow errors with `try?` or empty `catch {}` blocks. Propagate typed `Sendable` errors or render an explicit recoverable UI state.
5. **ADHD-First UX Constraint.** Every primary capture flow (logging a set with RIR/MMC/tension, mood check-in, starting a Minimum Viable Session) must be completable in <= 2 taps with zero guilt-inducing UX.
6. **Encode Repeated Mistakes Mechanically.** If an agent makes the same mistake twice, add a rule to `.swiftlint.yml` or `scripts/arch-check.sh` rather than adding another paragraph to `AGENTS.md`.
7. **Small Context, Clean Handoffs.** Keep files under 350 lines and functions under 45 lines so even small models can reason about an entire module cleanly. Always serialize progress to the GitHub Issue via `scripts/issue-handoff.sh`.
