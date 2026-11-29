# ADR-0001: Native Swift 6, SwiftUI, SwiftPM & XcodeGen

- **Status:** Accepted
- **Date:** 2026-11-28

## Context
Bio-Coach targets the Apple ecosystem (iPhone, Apple Watch, macOS) and requires deep integration with HealthKit (including Fitatu nutrition sync), watchOS workout logging, Live Activities rest timers, App Intents, and on-device health storage. The repository will be built primarily by AI coding agents of varying model sizes.

## Decision
1. Build natively with **Swift 6 + SwiftUI** across iOS 18+, watchOS 11+, and macOS 15+.
2. Isolate all business logic in **5 root SwiftPM packages** (`BioCoachDomain`, `BioCoachAnalytics`, `BioCoachSync`, `BioCoachCoach`, `BioCoachPersistence`) with `-warnings-as-errors` and strict concurrency enabled.
3. Generate `BioCoach.xcodeproj` declaratively from `project.yml` via **XcodeGen** and gitignore `.xcodeproj`.

## Consequences
- `swift test` executes all core logic on macOS in 1 to 2 seconds without booting an iOS Simulator.
- Agents can never corrupt `project.pbxproj` UUIDs or cause XML merge conflicts.
- Contributors must run `./scripts/gen-xcode.sh` after changing `project.yml`.
