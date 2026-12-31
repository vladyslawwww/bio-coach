# ADR-0010: Calm Kinetic Editorial Design System

- **Status:** Superseded by [ADR-0017](ADR-0017-spindle-brand-and-one-path-navigation.md)
- **Date:** 2026-12-27
- **Decided by:** Product Owner (after 3-lab cross-model council: `gpt-6.2-sol`, `gemini-helium`, GitHub Copilot)

## Context

Accumulated vertical slices (`#42` to `#77`) shipped functional coverage using bare SwiftUI `Form` sections and flat `.quaternary` gray boxes. Owner UAT found the UI cluttered, text-dense, low on visual hierarchy, and uninviting for daily ADHD and AuDHD use.

## Decision

1. **Aesthetic and behavioral foundation:** Adopt the Calm Kinetic Editorial system combining Apple Fitness+ clarity with Gentler Streak warmth, grounded in Self-Determination Theory, BJ Fogg Tiny Habits (`<= 2` taps for core actions), Cognitive Load Theory (progressive disclosure), and AuDHD Sensory Safety (no shame streaks).
2. **Asset Catalog tokens (`Apps/SpindleIOS/Resources/DesignTokens.xcassets`):** Define adaptive Any, Dark, and High Contrast color sets for surfaces (`CanvasPrimary`, `SurfaceCard`, `SurfaceSunken`, `StrokeSubtle`) and the five pillars (`PillarPhysique`, `PillarLongevity`, `PillarStrength`, `PillarConsistency`, `PillarReadiness`) plus `PillarSlateMist` for rest or missing data.
3. **Reusable SwiftUI Design System (`Apps/SpindleIOS/Sources/DesignSystem/`):** Centralize tokens (`SpindlePalette`, `SpindleSpacing`, `SpindleRadius`, `SpindleMotion`, `SpindlePillar`), global `SensorySafeMode` (`@AppStorage` + environment), and shared primitives (`SpindleSurfaceCard`, `BioHeroActionCard`, `BioPillarRingStrip`, `BioMetricTile`, `SpindleStatusBanner`, `BioDisclosureCard`, `BioMoodPicker`, `BioEmptyStateCard`, `BioArtworkSpot`).
4. **Hard UX invariants:** Keep working-set RIR, MMC, and tension inline in `<= 2` taps on Training; render missing pillar scores explicitly as "No data" instead of zero; stack pillar arcs at accessibility text sizes; preserve all 376 existing `AccessibilityID`s.
5. **Layer 1 enforcement:** Ban raw `.background(.quaternary`, `Color(.systemGray*`, and ad-hoc `RoundedRectangle(cornerRadius:` chrome outside `DesignSystem/` via `.swiftlint.yml`.

## Alternatives rejected

- **Separate cross-platform SwiftPM `SpindleDesignSystem` package:** Rejected after Stage 2 council review because Apple-only SwiftUI/Charts APIs would break Linux SwiftPM builds and complicate `SpindleWatch` / `BioCoachMacBridge` isolation; keeping it inside `Apps/SpindleIOS/Sources/DesignSystem/` preserves `monorepo.json` boundaries cleanly.
- **Tucking RIR/MMC/tension behind a set row:** Rejected because it violates the `<= 2` tap gym-floor logging contract.

## Consequences

- Feature screens (`DS-02` through `DS-05`) compose reusable visual primitives instead of hand-rolled gray boxes.
- Light, Dark, High Contrast, Reduce Motion, Dynamic Type, and Sensory Safe modes work consistently from shared tokens.
