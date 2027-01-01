# Spindle architecture overview

For the live, deterministically generated Mermaid diagrams of the monorepo DAG, end-to-end data flow, formal state machine, and public symbol inventory, see [generated-map.md](generated-map.md) (regenerated via `./scripts/gen-docs.sh` and verified on every commit).

## Dependency DAG

```text
SpindleDomain
  ├── SpindleAnalytics   (depends on: SpindleDomain)
  ├── SpindleSync        (depends on: SpindleDomain)
  ├── SpindlePersistence (depends on: SpindleDomain)
  └── SpindleClew       (depends on: SpindleDomain, SpindleAnalytics)

Apps/SpindleIOS          (depends on: all 5 packages)
Apps/SpindleWatch        (depends on: SpindleDomain, SpindleSync)
```

This DAG is **enforced mechanically** by `scripts/arch-check.sh` on every edit, commit, and CI run.

## Why SwiftPM Packages + XcodeGen?

1. **Zero `.xcodeproj` merge conflicts or UUID corruption:** Agents edit declarative `project.yml` or `Package.swift`, never 4,000-line `project.pbxproj` XML.
2. **Sub-second deterministic TDD:** All business logic compiles and tests via `swift test` on macOS without waiting for Xcode Simulator boots.
3. **Strict Swift 6 Concurrency:** Every package compiles with Swift 6 language mode, `ExistentialAny`, `InternalImportsByDefault`, and `-warnings-as-errors`.

## Data Flow

1. **Capture & Sync (`SpindleSync`):**
   - Apple HealthKit supplies workouts, steps, active energy, sleep stages/bedtime, resting HR, HRV, and calories/macros on days without a food log.
   - The food log keeps every item with its own numbers. Barcodes are looked up in Open Food Facts, and past days come from Fitatu's Excel export.
   - Apple Watch logs sets (load, reps, RIR, MMC, tension) and live workouts.
   - Manual/ADHD quick capture logs mood, energy, stress, gym membership fee, and Minimum Viable Sessions.
   - `HealthSnapshotMerger` deduplicates overlapping records deterministically per calendar day (`yyyy-MM-dd`).
2. **Local-First Storage (`SpindlePersistence`):**
   - Health records stay in on-device stores. WatchConnectivity transfers completed workouts directly to the paired iPhone. [ADR-0008](../decisions/ADR-0008-on-device-health-storage.md)
3. **Deterministic Intelligence (`SpindleAnalytics`):**
   - Computes how full each of the five pillars is (**Food, Movement, Strength, Mind, Sleep**), **Gym Membership ROI**, and **Lagged Correlation Findings** entirely on-device and deterministically.
4. **Clew, the BYOK AI assistant (`SpindleClew`):**
   - The native Clew harness uses OpenAI, Anthropic, or Gemini with a user-supplied API key stored in Keychain. Tracking and deterministic analytics run locally.
