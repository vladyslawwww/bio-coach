# Agent trust pyramid

Agent throughput is bottlenecked by verification, not code generation. Following Lauren Tan's inverse trust pyramid (`poteto/pstack`), Spindle pushes every constraint as far down into deterministic, zero-cooperation layers as possible. Prose is the last resort.

```text
                    +-------------------------------+
                    |  Layer 3: Prose & Judgment    |  AGENTS.md, skills, playbooks,
                    |  (~70-90% compliance)         |  show-me-your-work decision log
                    +-------------------------------+
               +-----------------------------------------+
               |  Layer 2: Behavioral & Formal Proof     |  Unit, integration, regression,
               |  (proves behavior, kills tautologies)   |  Hypothesis-style property tests,
               |                                         |  mutation testing, AC-* gates
               +-----------------------------------------+
        +-------------------------------------------------------+
        |  Layer 1: Compiler, Types, Structure & Linting        |  Swift 6 strict concurrency,
        |  (100% deterministic, impossible to bypass)           |  -warnings-as-errors, SwiftLint,
        |                                                       |  SwiftFormat, arch-check.sh,
        |                                                       |  unslop-check.sh, hooks, CI
        +-------------------------------------------------------+
```

## Layer 1: Compiler, types, structure, and static gates

Pick the strongest rung that fits the rule:

1. **Make invalid states unrepresentable.** Use Swift 6 value types, throwing initializers with typed `DomainValidationError`, `Sendable`, `ExistentialAny`, `InternalImportsByDefault`, and `-warnings-as-errors` (`./scripts/typecheck.sh`).
2. **Enforce architecture mechanically.** `./scripts/arch-check.sh` blocks forbidden cross-layer imports, tracked `.xcodeproj` bundles, non-deterministic `Date()` or `UUID()` in `SpindleAnalytics`, and packages missing tests.
3. **Ban unsafe patterns and AI slop mechanically.** `.swiftlint.yml` treats warnings as errors and blocks `!`, `try!`, silent `try?`, `print()`, `fatalError()`, secrets in `UserDefaults`, real-time sleeps in tests, wall-clock `Date()` in tests, and unreasoned `@testable import`. `./scripts/unslop-check.sh` blocks AI slop phrases, em-dashes, curly quotes, and oversized commit subjects.
4. **Automate outside model memory.** `.claude/settings.json` hooks (`PreToolUse`, `PostToolUse`, `Stop`), `lefthook.yml` (`pre-commit`, `commit-msg`, `pre-push`), and GitHub Actions CI run these checks with zero reliance on an agent remembering.

## Layer 2: Behavioral and formal verification

- **Spec-driven acceptance criteria (`AC-*`):** Every vertical slice issue lists explicit numbered criteria (`AC-1`, `AC-2`, ...). Each criterion maps to executable tests that pass before a PR opens.
- **Unit, integration, and regression tests:** Test observable behavior at public seams (`./scripts/test.sh`).
- **Property-based (Hypothesis-style) tests:** `SpindleTestSupport` runs seeded randomized trials with counterexample shrinking to verify universal invariants (score bounds `0...100`, monotonicity, merge idempotency, privacy redaction idempotency).
- **Mutation testing:** `./scripts/mutation-test.sh` mutates operators and boundary checks in pure packages and fails if tests fail to kill surviving mutants. Tautological tests cannot pass mutation testing. A PR is scored on the lines it changes, and a push to `develop` on a sample of every package.

## Layer 3: Prose and human judgment

Reserve `AGENTS.md`, `SCOPE.md`, `GLOSSARY.md`, skills, and `show-me-your-work` decision logs for product taste, ADHD UX judgment, and cross-session handoff context. Whenever an agent repeats a mistake, move the fix down from Layer 3 into Layer 1 or Layer 2 using `.agents/skills/retro-learn/SKILL.md`.
