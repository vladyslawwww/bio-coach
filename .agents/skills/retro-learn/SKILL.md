---
name: retro-learn
description: Continual-learning retrospective skill (inspired by poteto/continual-learning). Converts repeated agent mistakes or review findings into mechanical SwiftLint/arch-check rules instead of prose bloat.
disable-model-invocation: true
---

# Retro Learn (Turn Mistakes Into Mechanical Guardrails)

## Procedure
1. Review recent failed checks, PR review comments, or `status:blocked` handoffs.
2. Classify each root cause:
   - **Can it be enforced mechanically?** -> Add a rule to `.swiftlint.yml`, `scripts/arch-check.sh`, or `.claude/hooks/pre-tool-guard.sh` + add a test/check. (ALWAYS prefer this!)
   - **Is it a missing vocabulary/scope boundary?** -> Add one concise row to `GLOSSARY.md` or bullet to `SCOPE.md`.
   - **Is it a package-specific invariant?** -> Add a single high-signal bullet to `Packages/<Name>/AGENTS.md`.
3. Never bloat root `AGENTS.md` with redundant prose rules.
4. Verify with `./scripts/check.sh --all`.
