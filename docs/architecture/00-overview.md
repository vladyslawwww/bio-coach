# Bio-Coach architecture overview

For the live, deterministically generated Mermaid diagrams of the monorepo DAG, end-to-end data flow, formal state machine, and public symbol inventory, see [generated-map.md](generated-map.md) (regenerated via `./scripts/gen-docs.sh` and verified on every commit).

## Dependency DAG

```text
BioCoachDomain
  ├── BioCoachAnalytics   (depends on: BioCoachDomain)
  ├── BioCoachSync        (depends on: BioCoachDomain)
  ├── BioCoachPersistence (depends on: BioCoachDomain)
  └── BioCoachCoach       (depends on: BioCoachDomain, BioCoachAnalytics)

Apps/BioCoachIOS          (depends on: all 5 packages)
Apps/BioCoachWatch        (depends on: BioCoachDomain, BioCoachSync)
Apps/BioCoachMacBridge    (depends on: BioCoachDomain, BioCoachAnalytics, BioCoachCoach)
```

This DAG is **enforced mechanically** by `scripts/arch-check.sh` on every edit, commit, and CI run.

## Why SwiftPM Packages + XcodeGen?

1. **Zero `.xcodeproj` merge conflicts or UUID corruption:** Agents edit declarative `project.yml` or `Package.swift`, never 4,000-line `project.pbxproj` XML.
2. **Sub-second deterministic TDD:** All business logic compiles and tests via `swift test` on macOS without waiting for Xcode Simulator boots.
3. **Strict Swift 6 Concurrency:** Every package compiles with Swift 6 language mode, `ExistentialAny`, `InternalImportsByDefault`, and `-warnings-as-errors`.

## Data Flow

1. **Capture & Sync (`BioCoachSync`):**
   - Apple HealthKit supplies workouts, steps, active energy, sleep stages/bedtime, resting HR, HRV, and **Fitatu-synced calories/macros**.
   - Apple Watch logs sets (load, reps, RIR, MMC, tension) and live workouts.
   - Manual/ADHD quick capture logs mood, energy, stress, gym membership fee, and Minimum Viable Sessions.
   - `HealthSnapshotMerger` deduplicates overlapping records deterministically per calendar day (`yyyy-MM-dd`).
2. **Local-First Storage (`BioCoachPersistence`):**
   - Health records stay in on-device stores. WatchConnectivity transfers completed workouts directly to the paired iPhone. [ADR-0008](../decisions/ADR-0008-on-device-health-storage.md)
3. **Deterministic Intelligence (`BioCoachAnalytics`):**
   - Computes the 5 Pillar Scores (**Physique, Longevity, Strength, Consistency, Readiness**), **Gym Membership ROI**, and **Lagged Correlation Findings** entirely on-device and deterministically.
4. **BYO-Sub AI Coaching (`BioCoachCoach`):**
   - Takes pre-computed, PII-redacted `CoachingBriefRequest` summaries and produces calm, single-next-action ADHD-friendly briefs via:
     - On-device Apple Foundation Models (free, offline)
     - User's own API key (Anthropic / OpenAI / Gemini) stored in Keychain
     - Optional `BioCoachMacBridge` over LAN/Tailscale running the user's existing CLI subscriptions (`claude`, `codex`) on their MacBook.
