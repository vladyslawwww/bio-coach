<!-- GENERATED FILE: DO NOT EDIT MANUALLY. Run `./scripts/gen-docs.sh` to update. -->

# Technical architecture and app logic map

This file is generated deterministically from `monorepo.json`, Swift `Sources/`, `specs/formal/BioCoachSafety.cfg`, and `.agents/skills/`. Pre-commit hooks and CI reject any drift.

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
        BioCoachIOS["BioCoachIOS (2 symbols)"]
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

## 2. End-to-end app logic and data flow

```mermaid
flowchart LR
    subgraph inputs["External and user inputs"]
        HK["Apple HealthKit (steps, sleep, HR, HRV)"]
        Fitatu["Fitatu (calories and macros via HealthKit or import)"]
        WatchIn["Apple Watch sets (RIR, MMC, tension)"]
        Manual["ADHD 2-tap capture (mood, MVS, gym fee)"]
    end

    subgraph core["Pure Swift 6 local-first core"]
        Sync["BioCoachSync: HealthDataSourceProtocol, HealthSnapshotMerger"]
        Persist["BioCoachPersistence: HealthSnapshotRepositoryProtocol, InMemoryHealthSnapshotRepository"]
        Domain["BioCoachDomain: DailyNutrition, SleepRecord, MoodCheckIn, DailyHealthSnapshot (+7 more)"]
        Analytics["BioCoachAnalytics: CausalityCorrelationEngine, PillarScoringEngine"]
        Coach["BioCoachCoach: CoachBackendKind, CoachingBriefRequest, CoachingBriefResponse, SecretStoreProtocol (+2 more)"]
    end

    subgraph surfaces["Apple ecosystem surfaces"]
        IOS["BioCoachIOS (iPhone dashboard, Live Activities, widgets)"]
        WatchApp["BioCoachWatch (wrist set logger)"]
        MacBridge["BioCoachMacBridge (BYO CLI subscriptions over LAN or Tailscale)"]
    end

    HK --> Sync
    Fitatu --> Sync
    WatchIn --> Sync
    Manual --> Persist
    Sync --> Domain
    Sync --> Persist
    Persist --> Analytics
    Domain --> Analytics
    Analytics --> Coach
    Analytics --> IOS
    Coach --> IOS
    Coach --> MacBridge
    Sync --> WatchApp
```

## 3. Formal safety state machine (`specs/formal/BioCoachSafety.tla`)

Every workout session supports a reverse state (edit or delete back to `idle`), and every outbound coaching payload passes through `PrivacyRedactor` before leaving the device.

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> active: StartSession
    active --> saved: SaveSession
    active --> idle: EditOrDeleteSession
    saved --> idle: EditOrDeleteSession
```

**Verified formal invariants:** `TypeInvariant`, `NoDuplicateMergedWorkouts`, `PrivacyRedactionBeforeDispatch`

## 4. Live module and public symbol inventory

| Module | Layer | Internal deps | Symbols |
| --- | --- | --- | --- |
| `BioCoachAnalytics` | `engine` | BioCoachDomain | `CausalityCorrelationEngine`, `PillarScoringEngine` |
| `BioCoachCoach` | `orchestration` | BioCoachDomain, BioCoachAnalytics | `CoachBackendKind`, `CoachingBriefRequest`, `CoachingBriefResponse`, `SecretStoreProtocol`, `CoachProviderProtocol`, `PrivacyRedactor` |
| `BioCoachDomain` | `domain` | none | `DailyNutrition`, `SleepRecord`, `MoodCheckIn`, `DailyHealthSnapshot`, `GymMembershipROI`, `CoachPillarScores`, `CorrelationFinding`, `DataSourceKind`, `ExerciseSetLog`, `WorkoutSession`, `DomainValidationError` |
| `BioCoachIOS` | `apps` | BioCoachDomain, BioCoachAnalytics, BioCoachSync, BioCoachCoach, BioCoachPersistence | `AccessibilityID`, `BioCoachIOSApp` |
| `BioCoachMacBridge` | `apps` | BioCoachDomain, BioCoachAnalytics, BioCoachCoach | `BioCoachMacBridgeApp` |
| `BioCoachPersistence` | `engine` | BioCoachDomain | `HealthSnapshotRepositoryProtocol`, `InMemoryHealthSnapshotRepository` |
| `BioCoachSync` | `engine` | BioCoachDomain | `HealthDataSourceProtocol`, `HealthSnapshotMerger` |
| `BioCoachTestSupport` | `test-support` | none | `SeededGenerator`, `PropertyFailure`, `shrinkInt` |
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
