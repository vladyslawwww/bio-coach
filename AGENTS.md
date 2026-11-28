# Bio-Coach

Bio-Coach is an open-source, local-first, native Apple ecosystem (iPhone, Apple Watch, macOS) agentic health and gym control plane for busy and ADHD brains. It connects strength training (RIR, Mind-Muscle Connection, mechanical tension, Minimum Viable Sessions), NEAT/steps, calories and macros (Fitatu via HealthKit + import), sleep, gym membership ROI, and mood with deterministic scoring, lagged causality detection, and BYO-Subscription AI coaching.

Read [SCOPE.md](SCOPE.md) before proposing features, [GLOSSARY.md](GLOSSARY.md) before naming types, [docs/trust-pyramid.md](docs/trust-pyramid.md) for verification layers, and [docs/testing-guide.md](docs/testing-guide.md) before writing tests.

## Architecture map (strict dependency DAG)

```text
BioCoachDomain (pure Swift 6 value types, ZERO Apple UI/IO/HealthKit/Network imports)
 ├── BioCoachAnalytics   (pure deterministic 5-pillar scoring + correlation/causality engine)
 ├── BioCoachSync        (HealthKit/Fitatu/Manual protocols + deduplication)
 ├── BioCoachPersistence (local-first SwiftData+CloudKit repository protocols + test doubles)
 └── BioCoachCoach       (BYOK / Apple Foundation Models / MacBridge protocol + privacy redaction)
      └── Apps/BioCoachIOS, Apps/BioCoachWatch, Apps/BioCoachMacBridge
```

Read the local `AGENTS.md` inside any package or app directory before editing files there.

## Five ways to hurt yourself (hard bans)

1. **Editing `.xcodeproj` directly.** `BioCoach.xcodeproj` is generated and gitignored. Edit [project.yml](project.yml) or [Package.swift](Package.swift) and run `./scripts/gen-xcode.sh`.
2. **Breaking layer boundaries.** `BioCoachDomain` and `BioCoachAnalytics` must NEVER import `SwiftUI`, `UIKit`, `HealthKit`, `SwiftData`, or `URLSession`. Violations fail `./scripts/arch-check.sh`.
3. **Touching live user data or killing processes by pattern.** Never run `pkill -f`, never read/write a real Apple Health store in unit tests, and never store API keys in `UserDefaults` (use `SecretStoreProtocol`).
4. **Silently bypassing Swift 6 safety or test hygiene.** No force unwraps (`!`), no `try!`, no silent `try?`, no `print()`, no `fatalError()`, no `@unchecked Sendable` without `// SAFETY:`, no `Task.sleep` or wall-clock `Date()` in tests, and no unreasoned `@testable import`.
5. **Working without an issue, batching giant commits, or writing AI slop.** Every unit of work maps to a GitHub Issue, commits frequently (one logical, verified change per commit), passes `./scripts/unslop-check.sh`, and posts `./scripts/issue-handoff.sh` before ending a session.

## Multi-agent workflow (GitHub Issues as shared memory)

1. **Discovery and scoping:** Run `.agents/skills/grill-me/SKILL.md` -> `to-spec` -> `to-issues` to turn ideas into thin vertical-slice GitHub Issues (`status:ready`, `agent:claimable`) with numbered Acceptance Criteria (`AC-1`, `AC-2`, ...).
2. **Spec-driven execution (RPI + vertical TDD):** Follow Research -> Plan -> Implement (`.agents/skills/rpi-research`, `rpi-plan`, `rpi-implement`) and `.agents/skills/tdd/SKILL.md`. Work one AC at a time, test behavior at public seams, avoid tautological tests, and commit each green verifiable unit.
3. **Claiming, audit trail, and handoffs:** Claim with `./scripts/issue-handoff.sh claim <issue-number>`. Read the latest `<!-- AGENT-HANDOFF -->` comment first. Use `.agents/skills/show-me-your-work/SKILL.md` for long autonomous runs, apply `.agents/skills/unslop/SKILL.md` to all text, and post a handoff before stopping or opening a PR.

## Hit every surface checklist

Before marking a feature or PR ready, verify every applicable surface and state which applied:

- **Domain and analytics:** Typed invariants in `BioCoachDomain`, behavioral + property tests in `BioCoachAnalytics`, mutation tests green.
- **iOS (`Apps/BioCoachIOS`):** SwiftUI view, Dynamic Type, dark mode, ADHD 2-tap quick capture.
- **Watch (`Apps/BioCoachWatch`):** Wrist logging or explicit "not applicable on watchOS" note.
- **Sync (`BioCoachSync`):** HealthKit / Fitatu deduplication path (no double-counted calories/workouts).
- **BYO-Sub and privacy (`BioCoachCoach`):** Works offline without AI; redacts PII before external calls.
- **Reverse states:** Every create/log/connect action has an edit, undo, or delete path.
- **Docs and glossary:** Update `GLOSSARY.md` or `docs/` if domain concepts or contracts changed.

## Commands (context-efficient silent wrappers)

<important if="you edited any Swift file, doc, script, skill, or config">
Run `./scripts/check.sh --changed` before committing or finishing your turn. Commit one logical green change at a time, and run `./scripts/unslop-check.sh --repo` on docs/walkthroughs.
</important>

- `./scripts/bootstrap.sh`: Install git hooks (`lefthook`) and generate `BioCoach.xcodeproj`.
- `./scripts/check.sh --changed`: Fast gate (agent-config, arch-check, unslop, swiftformat, swiftlint, Swift 6 typecheck, swift test). Prints `✓` on success and full output ONLY on failure.
- `./scripts/check.sh --all`: Full CI gate, adding mutation testing (`scripts/mutation-test.sh`) and XcodeGen verification.
- `./scripts/mutation-test.sh`: Run mutation testing on pure packages to catch weak or tautological tests.
- `./scripts/format.sh --fix`: Deterministically auto-format Swift files.
- `./scripts/test.sh [filter]`: Run Swift Testing suites cleanly.

## Deep references (read on demand)

- [docs/trust-pyramid.md](docs/trust-pyramid.md): Lauren Tan's inverse trust pyramid mapped to Bio-Coach gates.
- [docs/testing-guide.md](docs/testing-guide.md): Matt Pocock + Lauren Tan + Theo Browne testing rules (unit, property, integration, regression, mutation, anti-tautology).
- [docs/pipeline-synthesis.md](docs/pipeline-synthesis.md): How Dex Horthy, Lauren Tan (`poteto`), Matt Pocock, and Theo Browne (`t3code`) pipelines combine here.
- [docs/agent-principles.md](docs/agent-principles.md): Non-negotiable engineering principles.
- [docs/architecture/00-overview.md](docs/architecture/00-overview.md): System architecture and data flow.
- [playbooks/autonomous-slice.md](playbooks/autonomous-slice.md): End-to-end playbook for autonomous issue execution.
