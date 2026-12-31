# Agentic engineering pipeline synthesis

This repository synthesizes practices from four agentic engineering systems, adapted for **native Swift 6 / iOS / watchOS / macOS** so even small models cannot silently ship broken architecture, weak tests, or AI slop.

## 1. Dex Horthy (HumanLayer: context engineering and RPI)
- **Concise root `AGENTS.md` with progressive disclosure:** Root instructions stay short and point to deep docs (`docs/architecture/`, `docs/decisions/`) and package-local `AGENTS.md` files (`Packages/*/AGENTS.md`) so agents avoid context rot.
- **Research -> Plan -> Implement (RPI) with intentional compaction:** `.agents/skills/rpi-research`, `rpi-plan`, and `rpi-implement` write compact artifacts under `.agents/artifacts/issue-<N>/` and start fresh sessions between phases.
- **Context-efficient silent check wrappers:** `scripts/check.sh`, `scripts/lint.sh`, `scripts/format.sh`, `scripts/typecheck.sh`, and `scripts/test.sh` print one checkmark line on success and emit full diagnostics only on failure.

## 2. Lauren Tan (`@poteto` / `pstack`: trust pyramid, unslop, and verifiable units)
- **Inverse agent trust pyramid ([docs/trust-pyramid.md](trust-pyramid.md)):** Push every guardrail down to the strongest deterministic layer (Swift 6 compiler/types -> static lint/arch/unslop -> behavioral, property, and mutation tests -> prose only for judgment).
- **Unslop discipline (`.agents/skills/unslop` + `scripts/unslop-check.sh`):** Mechanically rejects em-dashes, curly quotes, AI buzzwords, chatbot phrases, and bloated commit messages across docs, comments, PRs, and commits.
- **Sequence verifiable units and show your work:** Commit one logical, green change at a time, and record multi-phase autonomous decisions in `.agents/artifacts/issue-<N>/decisions.tsv` (`.agents/skills/show-me-your-work`).
- **Event-driven hooks and continual learning:** `.claude/settings.json` (`PreToolUse`, `PostToolUse`, `Stop`) + `lefthook.yml` enforce checks outside model memory. `.agents/skills/retro-learn` promotes recurring errors into lint or arch rules.

## 3. Matt Pocock (`mattpocock/skills`: grill -> spec -> vertical slices -> seam TDD)
- **Spec-driven pipeline:** `.agents/skills/grill-me` -> `to-spec` -> `to-issues` -> `tdd` -> `verify-and-ship`, with numbered mandatory Acceptance Criteria (`AC-1`, `AC-2`, ...) per vertical slice.
- **Adapted skills:** `writing-for-agents`, `prototype` and `diagnosing-bugs` follow his originals, rewritten for SwiftUI and this repo's checks.
- **Behavior over implementation and zero tautological tests ([docs/testing-guide.md](testing-guide.md)):** Test at public seams, mock only at system boundaries, work one vertical slice at a time, and kill tautologies with `./scripts/mutation-test.sh`.
- **Explicit scope, glossary, and GitHub Issues shared memory:** `SCOPE.md`, `GLOSSARY.md`, structured issue templates, 25 canonical labels, and `scripts/issue-handoff.sh` (`<!-- AGENT-HANDOFF -->`).

## 4. Theo Browne (`pingdotgg/t3code`: deterministic guardrails and multi-surface discipline)
- **Single-source instructions:** `CLAUDE.md` contains `@AGENTS.md` so every harness reads identical rules.
- **Ways to hurt yourself and Hit every surface:** Hard bans on `.xcodeproj` edits, `pkill -f`, live HealthKit writes in tests, and secrets in `UserDefaults`, paired with an Apple-surface checklist.
- **Custom architectural and test-hygiene linters:** `scripts/arch-check.sh` and `.swiftlint.yml` enforce layer imports, ban `Task.sleep` and wall-clock `Date()` in tests, require quarantine issues on disabled tests, and gate `@testable import`.
- **Fast changed-only checks (`--changed`) vs full CI (`--all`)** including property tests (`BioCoachTestSupport`), integration tests, regression tests, and mutation testing.
