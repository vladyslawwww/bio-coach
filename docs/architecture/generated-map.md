<!-- GENERATED FILE: DO NOT EDIT MANUALLY. Run `./scripts/gen-docs.sh` to update. -->

# Technical architecture and app logic map

This file is generated deterministically from `monorepo.json`, Swift `Sources/`, `specs/formal/BioCoachSafety.tla`, `specs/formal/BioCoachSafety.cfg`, and `.agents/skills/`. Pre-commit hooks and CI reject any drift.

## 1. Monorepo module dependency DAG

```mermaid
flowchart TD
    subgraph layer_0_test_support["Layer 0: test-support"]
        BioCoachTestSupport["BioCoachTestSupport (3 symbols)"]
    end
    subgraph layer_1_domain["Layer 1: domain"]
        BioCoachDomain["BioCoachDomain (11 symbols)"]
    end
    subgraph layer_2_engine["Layer 2: engine"]
        BioCoachAnalytics["BioCoachAnalytics (2 symbols)"]
        BioCoachPersistence["BioCoachPersistence (2 symbols)"]
        BioCoachSync["BioCoachSync (2 symbols)"]
    end
    subgraph layer_3_orchestration["Layer 3: orchestration"]
        BioCoachCoach["BioCoachCoach (6 symbols)"]
    end
    subgraph layer_4_apps["Layer 4: apps"]
        BioCoachIOS["BioCoachIOS (1 symbol)"]
        BioCoachMacBridge["BioCoachMacBridge (1 symbol)"]
        BioCoachWatch["BioCoachWatch (1 symbol)"]
    end
    BioCoachAnalytics --> BioCoachDomain
    BioCoachCoach --> BioCoachAnalytics
    BioCoachCoach --> BioCoachDomain
    BioCoachIOS --> BioCoachAnalytics
    BioCoachIOS --> BioCoachCoach
    BioCoachIOS --> BioCoachDomain
    BioCoachIOS --> BioCoachPersistence
    BioCoachIOS --> BioCoachSync
    BioCoachMacBridge --> BioCoachAnalytics
    BioCoachMacBridge --> BioCoachCoach
    BioCoachMacBridge --> BioCoachDomain
    BioCoachPersistence --> BioCoachDomain
    BioCoachSync --> BioCoachDomain
    BioCoachWatch --> BioCoachDomain
    BioCoachWatch --> BioCoachSync
```

## 2. Core data flow (implemented contracts and planned surfaces)

Solid arrows show implemented package contracts from `monorepo.json`; dashed arrows mark planned external platform integrations.

```mermaid
flowchart LR
    subgraph planned_inputs["Planned platform inputs"]
        HK["Apple HealthKit + Fitatu nutrition (planned adapter)"]
        WatchIn["Apple Watch set logging (planned)"]
        Manual["ADHD 2-tap capture (planned)"]
    end

    subgraph core["Implemented Swift 6 packages"]
        Sync["BioCoachSync: HealthDataSourceProtocol, HealthSnapshotMerger"]
        Persist["BioCoachPersistence: HealthSnapshotRepositoryProtocol, InMemoryHealthSnapshotRepository"]
        Domain["BioCoachDomain: CoachPillarScores, CorrelationFinding, DailyHealthSnapshot, DailyNutrition (+7 more)"]
        Analytics["BioCoachAnalytics: CausalityCorrelationEngine, PillarScoringEngine"]
        Coach["BioCoachCoach: CoachBackendKind, CoachProviderProtocol, CoachingBriefRequest, CoachingBriefResponse (+2 more)"]
    end

    subgraph surfaces["Native app targets (scaffolded)"]
        IOS["BioCoachIOS: BioCoachIOSApp"]
        WatchApp["BioCoachWatch: BioCoachWatchApp"]
        MacBridge["BioCoachMacBridge: BioCoachMacBridgeApp"]
    end

    HK -.-> Sync
    WatchIn -.-> Sync
    Manual -.-> Persist
    Sync --> Domain
    Persist --> Domain
    Analytics --> Domain
    Coach --> Domain
    Coach --> Analytics
    IOS --> Analytics
    IOS --> Domain
    WatchApp --> Domain
    MacBridge --> Coach
```

## 3. Formal safety state machine (`specs/formal/BioCoachSafety.tla`)

Transitions below are parsed directly from `specs/formal/BioCoachSafety.tla`.

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> active: StartSession
    active --> saved: SaveSession
    active --> idle: EditOrDeleteSession
    saved --> idle: EditOrDeleteSession
```

**Verified formal invariants:** `TypeInvariant`, `NoDuplicateMergedWorkouts`, `PrivacyRedactionBeforeDispatch`

## 4. Live module public API and app entrypoint inventory

| Module | Layer | Internal deps | Public API / App Entrypoint |
| --- | --- | --- | --- |
| `BioCoachAnalytics` | `engine` | BioCoachDomain | `CausalityCorrelationEngine`, `PillarScoringEngine` |
| `BioCoachCoach` | `orchestration` | BioCoachDomain, BioCoachAnalytics | `CoachBackendKind`, `CoachProviderProtocol`, `CoachingBriefRequest`, `CoachingBriefResponse`, `PrivacyRedactor`, `SecretStoreProtocol` |
| `BioCoachDomain` | `domain` | none | `CoachPillarScores`, `CorrelationFinding`, `DailyHealthSnapshot`, `DailyNutrition`, `DataSourceKind`, `DomainValidationError`, `ExerciseSetLog`, `GymMembershipROI`, `MoodCheckIn`, `SleepRecord`, `WorkoutSession` |
| `BioCoachIOS` | `apps` | BioCoachDomain, BioCoachAnalytics, BioCoachSync, BioCoachCoach, BioCoachPersistence | `BioCoachIOSApp` |
| `BioCoachMacBridge` | `apps` | BioCoachDomain, BioCoachAnalytics, BioCoachCoach | `BioCoachMacBridgeApp` |
| `BioCoachPersistence` | `engine` | BioCoachDomain | `HealthSnapshotRepositoryProtocol`, `InMemoryHealthSnapshotRepository` |
| `BioCoachSync` | `engine` | BioCoachDomain | `HealthDataSourceProtocol`, `HealthSnapshotMerger` |
| `BioCoachTestSupport` | `test-support` | none | `PropertyFailure`, `SeededGenerator`, `shrinkInt` |
| `BioCoachWatch` | `apps` | BioCoachDomain, BioCoachSync | `BioCoachWatchApp` |

## 5. Canonical agent skills (`.agents/skills/`)

| Skill | Purpose |
| --- | --- |
| `course-correct` | Triggered whenever the owner corrects an agent mistake or redirects behavior. Analyzes root cause and encodes the fix at the strongest possible rung of Lauren Tan's Trust Pyramid. |
| `grill-me` | Relentlessly interview the user about a feature idea to resolve every product, ADHD UX, data-sync, and architectural decision before writing a spec or code. |
| `handoff-issue` | Post a deterministic, machine-readable `<!-- AGENT-HANDOFF -->` checkpoint on a GitHub Issue so any other agent (including smaller models) can resume work with zero lost context. |
| `harness-feedback` | Agentic harness feedback loop. Log environment friction, promote recurring issues into deterministic Layer 1/2 checks or scripts, and verify improvements across all supported harnesses. |
| `pick-issue` | Multi-agent coordination skill to select and claim the highest-priority ready GitHub Issue, read any prior agent handoff checkpoints, and set up the working branch cleanly. |
| `record-adr` | Record durable architectural or owner product decisions as concise ADRs under docs/decisions/ without creating ADR spam for trivial changes. |
| `retro-learn` | Continual-learning retrospective skill (inspired by poteto/continual-learning). Converts repeated agent mistakes or review findings into mechanical SwiftLint/arch-check rules instead of prose bloat. |
| `rpi-implement` | Dex Horthy / HumanLayer Implement phase. Execute an approved `.agents/artifacts/issue-<N>/plan.md` step-by-step using TDD and deterministic checks, preferably from a fresh context window. |
| `rpi-plan` | Dex Horthy / HumanLayer Plan phase. Turn `.agents/artifacts/issue-<N>/research.md` and the GitHub Issue into an explicit, step-by-step, TDD-ordered `.agents/artifacts/issue-<N>/plan.md`. |
| `rpi-research` | Dex Horthy / HumanLayer Research phase. Read-only codebase and issue investigation that writes a compact `.agents/artifacts/issue-<N>/research.md` artifact without modifying source code. |
| `show-me-your-work` | Maintain a concise TSV decision trail for long-running or multi-phase autonomous runs so humans and incoming agents can audit what was decided, why, and on what evidence. |
| `tdd` | Strict vertical-slice Red-Green TDD and Spec-Driven Development workflow using Swift Testing (`import Testing`), property tests, and mutation checks. |
| `to-issues` | Decompose an approved `type:spec` GitHub Issue into small, independently testable vertical-slice issues (`type:slice`, `status:ready`, `agent:claimable`) that even small models can execute safely. |
| `to-spec` | Convert a clarified feature idea into a formal Bio-Coach specification GitHub Issue (`type:spec`) grounded in SCOPE.md, GLOSSARY.md, and existing package boundaries. |
| `unslop` | Cut AI writing tells from commits, PR descriptions, docs, walkthroughs, and comments. Apply before every commit, handoff, or PR. |
| `update-deps` | Safely update Homebrew dev tools (Brewfile), mise config, and SwiftPM dependencies with full verification and automatic rollback on failure. |
| `verify-and-ship` | Poteto + T3 Code verification-first shipping workflow. Strips slop, runs deterministic checks, walks Hit Every Surface, opens a clean PR, and updates the linked GitHub Issue. |
| `verify-app` | Build, boot, and interactively click through BioCoachIOS in the iOS Simulator across T3 Code, OpenCode, Codex, Antigravity, and Claude Code to prove UI flows work at runtime. |
