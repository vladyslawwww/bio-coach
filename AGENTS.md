# Bio-Coach

Bio-Coach is an open-source, local-first, native Apple ecosystem (iPhone, Apple Watch, macOS) agentic health and gym control plane for busy and ADHD brains. It connects strength training (RIR, Mind-Muscle Connection, mechanical tension, Minimum Viable Sessions), NEAT/steps, calories and macros (Fitatu via HealthKit + import), sleep, gym membership ROI, and mood with deterministic scoring, lagged causality detection, and BYO-Subscription AI coaching.

Read [SCOPE.md](SCOPE.md) before proposing features, [GLOSSARY.md](GLOSSARY.md) before naming types, [docs/trust-pyramid.md](docs/trust-pyramid.md) for verification layers, and [docs/testing-guide.md](docs/testing-guide.md) before writing tests.

## Strict monorepo DAG ([monorepo.json](monorepo.json))

```text
BioCoachDomain (pure Swift 6 value types, Foundation ONLY)
 ├── BioCoachAnalytics   (pure deterministic 5-pillar scoring + causality engine)
 ├── BioCoachSync        (HealthKit/Fitatu/Manual protocols + deduplication)
 ├── BioCoachPersistence (local-first SwiftData+CloudKit repository protocols + test doubles)
 └── BioCoachCoach       (BYOK / Apple Foundation Models / MacBridge protocol + privacy redaction)
      └── Apps/BioCoachIOS, Apps/BioCoachWatch, Apps/BioCoachMacBridge (+ future ecosystem apps)
```

Read the local `AGENTS.md` inside any package or app directory before editing files there. Zero circular dependencies or undeclared imports are allowed (`./scripts/arch-check.sh`).

## Five ways to hurt yourself (hard bans)

1. **Editing `.xcodeproj` directly.** `BioCoach.xcodeproj` is generated and gitignored. Edit [project.yml](project.yml), [Package.swift](Package.swift), or [monorepo.json](monorepo.json) and run `./scripts/gen-xcode.sh`.
2. **Breaking layer boundaries or creating circular imports.** Every module and allowed dependency lives in [monorepo.json](monorepo.json). Violations fail `./scripts/arch-check.sh`.
3. **Touching live user data or killing processes by pattern.** Never run `pkill -f`, never touch real Apple Health stores in tests, and never store API keys in `UserDefaults` (use `SecretStoreProtocol`).
4. **Taking lazy shortcuts or bypassing Swift 6 safety.** No `!`, `try!`, silent `try?`, `print()`, `fatalError()`, `swiftlint:disable:all`, unreasoned `swiftlint:disable`, bare `TODO` without `(#<issue>)`, `Task.sleep` or `Date()` in tests, or unreasoned `@testable import`. Fix root causes; subtract before adding.
5. **Skipping issues, batching giant commits, or writing AI slop.** Map every change to a GitHub Issue, commit one logical green change at a time, pass `./scripts/unslop-check.sh`, and post `./scripts/issue-handoff.sh` before ending a session.

## Multi-agent and harness workflow

1. **Discovery to vertical slices:** `.agents/skills/grill-me` -> `to-spec` -> `to-issues` (`status:ready`, `agent:claimable`, numbered `AC-1`, `AC-2`, ...).
2. **Spec-driven execution (RPI + TDD + Runtime Proof):** Research -> Plan -> Implement (`.agents/skills/rpi-*`) + vertical seam TDD (`tdd`). For UI changes, launch and click through the real app (`verify-app`, [docs/app-verification.md](docs/app-verification.md)).
3. **Shared memory and harness feedback loop:** Claim via `./scripts/issue-handoff.sh claim <N>`. Log environment friction via `./scripts/harness-feedback.sh` (`harness-feedback` skill) and push fixes down into Layer 1/2 checks. Update dev tools/deps safely via `./scripts/update-tools.sh` (`update-deps`).

## Hit every surface checklist

State which surfaces applied before marking work ready: **Domain/Analytics** (types, property + mutation + formal checks), **iOS** (Dynamic Type, dark mode, <=2-tap capture, runtime Simulator check), **Watch**, **Sync** (HealthKit/Fitatu dedup), **BYO-Sub/Privacy** (offline + PII redaction), **Reverse States** (edit/undo/delete), **Docs/Glossary**.

## Commands (context-efficient silent wrappers)

<important if="you edited any Swift file, doc, script, skill, or config">
Run `./scripts/check.sh --changed` before committing or finishing your turn. Run `./scripts/check.sh --all` before opening a PR on core packages or scripts.
</important>

- `./scripts/check.sh --changed`: Fast gate (agent-config, context-budget, arch+cycles, unslop, format, lint, Swift 6 typecheck, tests).
- `./scripts/check.sh --all`: Full pyramid (adds perf-gate, code-metrics, formal-verify, mutation-test, xcodegen).
- `./scripts/verify-ios-app.sh`: Build, boot iOS Simulator, launch `BioCoachIOS`, and capture screenshot.
- `./scripts/update-tools.sh [--check|--all]`: Update Brewfile tools and SwiftPM deps with automatic rollback.
- `./scripts/harness-feedback.sh [log|audit]`: Record and close harness friction items.

## Deep references (read on demand)

- [docs/trust-pyramid.md](docs/trust-pyramid.md) | [docs/testing-guide.md](docs/testing-guide.md) | [docs/agent-principles.md](docs/agent-principles.md)
- [docs/harness-compatibility.md](docs/harness-compatibility.md) | [docs/app-verification.md](docs/app-verification.md) | [docs/pipeline-synthesis.md](docs/pipeline-synthesis.md)
