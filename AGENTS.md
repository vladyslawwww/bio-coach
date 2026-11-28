# Bio-Coach

Bio-Coach is an open-source, local-first, native Apple ecosystem (iPhone, Apple Watch, macOS) agentic health and gym control plane for busy and ADHD brains. It connects strength training (RIR, Mind-Muscle Connection, mechanical tension, Minimum Viable Sessions), NEAT/steps, calories and macros (Fitatu via HealthKit + import), sleep, gym membership ROI, and mood with deterministic scoring, lagged causality detection, and BYO-Subscription AI coaching.

Read [SCOPE.md](SCOPE.md), [GLOSSARY.md](GLOSSARY.md), [docs/trust-pyramid.md](docs/trust-pyramid.md), [docs/testing-guide.md](docs/testing-guide.md), and [docs/gitops-workflow.md](docs/gitops-workflow.md).

## Strict monorepo DAG ([monorepo.json](monorepo.json))

```text
BioCoachDomain (pure Swift 6 value types, Foundation ONLY)
 ├── BioCoachAnalytics   (pure deterministic 5-pillar scoring + causality engine)
 ├── BioCoachSync        (HealthKit/Fitatu/Manual protocols + deduplication)
 ├── BioCoachPersistence (local-first SwiftData+CloudKit repository protocols + test doubles)
 └── BioCoachCoach       (BYOK / Apple Foundation Models / MacBridge protocol + privacy redaction)
      └── Apps/BioCoachIOS, Apps/BioCoachWatch, Apps/BioCoachMacBridge (+ future ecosystem apps)
```

Read local `AGENTS.md` files before editing a module. Zero circular imports (`./scripts/arch-check.sh`) and zero re-implemented helpers/types (`./scripts/symbol-check.sh --list` before creating new code).

## Five ways to hurt yourself (hard bans)

1. **Editing `.xcodeproj` directly.** Edit [project.yml](project.yml), [Package.swift](Package.swift), or [monorepo.json](monorepo.json) and run `./scripts/gen-xcode.sh`.
2. **Breaking layer boundaries, creating circular imports, or re-implementing existing helpers.** Check `monorepo.json` and `./scripts/symbol-check.sh --list` first.
3. **Touching live user data or killing processes by pattern.** Never run `pkill -f`, never touch live HealthKit in tests, and never store secrets in `UserDefaults` (use `SecretStoreProtocol`).
4. **Taking lazy shortcuts or bypassing Swift 6 safety.** No `!`, `try!`, silent `try?`, `print()`, `fatalError()`, `swiftlint:disable:all`, unreasoned `swiftlint:disable`, bare `TODO` without `(#<issue>)`, `Task.sleep` or `Date()` in tests, or unreasoned `@testable import`. Fix root causes; subtract before adding.
5. **Pushing directly to protected branches, skipping issues, or writing AI slop.** Branch `issue-<N>-<slug>` from `develop`, open reviewed CI-gated PRs (`develop` experimental -> Release PR to `main` stable), commit one logical green change at a time, pass `./scripts/unslop-check.sh`, and post `./scripts/issue-handoff.sh` before ending a session.

## Multi-agent workflow, ADRs, and owner course corrections

1. **Discovery to slices:** `grill-me` -> `to-spec` -> `to-issues` (`status:ready`, `agent:claimable`, numbered `AC-1`, `AC-2`, ...).
2. **Spec-driven execution:** RPI (`rpi-research`, `rpi-plan`, `rpi-implement`) + vertical seam TDD (`tdd`) + runtime Simulator proof (`verify-app`).
3. **Durable decisions (ADRs):** Record costly-to-reverse architectural or owner product decisions in [docs/decisions/](docs/decisions/README.md) via `record-adr` (skip ADRs for trivial slices).
4. **Owner course corrections & harness loop:** Whenever the owner corrects you, run `course-correct`: diagnose root cause, encode a permanent rule at the lowest possible rung of Lauren Tan's Trust Pyramid (Layer 1 compiler/lint/script -> Layer 2 test/formal -> Layer 3 ADR), and log it via `./scripts/harness-feedback.sh`.

## Hit every surface checklist

State which applied before opening a PR: **Domain/Analytics** (types, property + mutation + formal), **iOS** (Dynamic Type, dark mode, <=2-tap, Simulator proof), **Watch**, **Sync** (HealthKit/Fitatu dedup), **BYO-Sub/Privacy** (offline + PII redaction), **Reverse States** (edit/undo/delete), **Docs/ADRs/Glossary**.

## Commands (context-efficient silent wrappers)

<important if="you edited any Swift file, doc, script, skill, or config">
Run `./scripts/check.sh --changed` before committing or finishing your turn. Run `./scripts/check.sh --all` before opening a PR on core packages or scripts.
</important>

- `./scripts/check.sh --changed`: Fast gate (agent-config, context-budget, arch+cycles, symbol-check, unslop, format, lint, typecheck, tests).
- `./scripts/check.sh --all`: Full pyramid (adds perf-gate, code-metrics, formal-verify, mutation-test, xcodegen).
- `./scripts/symbol-check.sh --list`: List every existing type, protocol, and helper before writing new code.
- `./scripts/verify-ios-app.sh` | `./scripts/update-tools.sh [--check|--all]` | `./scripts/harness-feedback.sh [log|audit]`.

## Deep references (read on demand)

- [docs/trust-pyramid.md](docs/trust-pyramid.md) | [docs/testing-guide.md](docs/testing-guide.md) | [docs/gitops-workflow.md](docs/gitops-workflow.md)
- [docs/agent-principles.md](docs/agent-principles.md) | [docs/harness-compatibility.md](docs/harness-compatibility.md) | [docs/app-verification.md](docs/app-verification.md)
