# ADR-0009: Clean-room science-based hypertrophy engine and mesocycle autoregulation

- **Status:** Accepted
- **Date:** 2026-12-27
- **Decided by:** Project owner (Issue #91)

## Context

Spindle started with single-exercise double progression (`TrainingProgressionEngine`) with a basic soreness and energy check. Advanced hypertrophy training apps (RP Strength Hypertrophy, MacroFactor Workouts, Alpha Progression, JuggernautAI) rely on multi-week mesocycles, per-muscle volume landmarks (`MV`, `MEV`, `MAV`, `MRV`), fractional indirect set accounting, Stimulus-to-Fatigue Ratio (SFR) exercise selection, advanced set techniques, barbell plate calculators, and biofeedback-driven autoregulation.

Per `SCOPE.md`, Spindle must remain 100% local-first, offline-capable, open-source, clean-room, and designed for ADHD and AuDHD brains without shame streaks or proprietary backend dependencies.

## Decision

1. **Pure deterministic domain engines (`SpindleDomain`):**
   - Add `MuscleGroup`, `VolumeLandmarks`, `SetTechnique`, `EquipmentKind`, `ExerciseDefinition`, `MesocyclePlan`, `MuscleBiofeedback`, and `MesocycleWeekAdjustment`.
   - Ship a built-in curated `ExerciseCatalog` (50+ movements) encoding primary and fractional secondary muscle weights, SFR ratings, joint stress tiers, default rep ranges, and equipment-aware load steps.
   - Implement `MesocycleEngine` (split templates, 4-8 week RIR wave progression ending in a deload week, and exercise swaps) and `MesocycleAutoregulationEngine` (deterministic set deltas from soreness, pump, joint pain, and workload; joint-pain swap triggers; automatic early deload detection).
   - Implement `PlateCalculator` for per-side barbell plate breakdown and warm-up ramp generation.
   - Extend `ExerciseSetLog` with defaults (`technique: SetTechnique = .straight`, `muscleGroup: MuscleGroup? = nil`).
2. **Fractional volume analytics (`SpindleAnalytics`):**
   - Add `HypertrophyVolumeEngine` computing weekly direct (`1.0`) + indirect (`0.5`) hard sets per muscle group and classifying landmark zones (`belowMaintenance`, `maintenance`, `productive`, `nearLimit`, `overLimit`). Coach reports them in `analyze_training_progress`.
3. **Local-first persistence (`SpindlePersistence`):**
   - Persist active mesocycles via `MesocycleRepositoryProtocol` (`InMemoryMesocycleRepository` and `FileMesocycleRepository` under `Application Support/Spindle/mesocycle.json`).
4. **Coach runs the block (`SpindleIOS`, see [ADR-0012](ADR-0012-faster-than-a-prompt-ui-and-byok-harness.md)):**
   - Coach starts, advances, swaps and clears training blocks through `update_mesocycle`, and suggests the next load, reps and sets in `get_exercise_progress`.
   - The app keeps the searchable exercise picker and the plate calculator, which are faster than a prompt.

## Consequences

- Every hypertrophy planning, volume accounting, and autoregulation calculation runs 100% offline in pure Swift 6 and is covered by unit, property, and mutation tests.
- Zero proprietary APIs, cloud servers, or external dependencies are required.
