# ADR-0009: Clean-room science-based hypertrophy engine and mesocycle autoregulation

- **Status:** Accepted
- **Date:** 2026-12-27
- **Decided by:** Project owner (Issue #91)

## Context

Bio-Coach previously offered single-exercise double progression (`TrainingProgressionEngine`) with a basic soreness and energy check. Advanced hypertrophy training apps (RP Strength Hypertrophy, MacroFactor Workouts, Alpha Progression, JuggernautAI) rely on multi-week mesocycles, per-muscle volume landmarks (`MV`, `MEV`, `MAV`, `MRV`), fractional indirect set accounting, Stimulus-to-Fatigue Ratio (SFR) exercise selection, advanced set techniques, barbell plate calculators, and biofeedback-driven autoregulation.

Per `SCOPE.md`, Bio-Coach must remain 100% local-first, offline-capable, open-source, clean-room, and designed for ADHD and AuDHD brains without shame streaks or proprietary backend dependencies.

## Decision

1. **Pure deterministic domain engines (`BioCoachDomain`):**
   - Add `MuscleGroup`, `VolumeLandmarks`, `SetTechnique`, `EquipmentKind`, `ExerciseDefinition`, `MesocyclePlan`, `MuscleBiofeedback`, and `MesocycleWeekAdjustment`.
   - Ship a built-in curated `ExerciseCatalog` (50+ movements) encoding primary and fractional secondary muscle weights, SFR ratings, joint stress tiers, default rep ranges, and equipment-aware load steps.
   - Implement `MesocycleEngine` (split templates, 4-8 week RIR wave progression ending in a deload week, and ADHD MVS priority compression) and `MesocycleAutoregulationEngine` (deterministic set deltas from soreness, pump, joint pain, and workload; joint-pain swap triggers; automatic early deload detection).
   - Implement `PlateCalculator` for per-side barbell plate breakdown and warm-up ramp generation.
   - Extend `ExerciseSetLog` with backward-compatible Codable defaults (`technique: SetTechnique = .straight`, `muscleGroup: MuscleGroup? = nil`).
2. **Fractional volume analytics (`BioCoachAnalytics`):**
   - Add `HypertrophyVolumeEngine` computing weekly direct (`1.0`) + indirect (`0.5`) hard sets per muscle group and classifying landmark zones (`belowMV`, `maintenance`, `productive`, `approachingMRV`, `exceedsMRV`).
3. **Local-first persistence (`BioCoachPersistence`):**
   - Persist active mesocycles via `MesocycleRepositoryProtocol` (`InMemoryMesocycleRepository` and `FileMesocycleRepository` under `Application Support/BioCoach/mesocycle.json`).
4. **Native Apple HIG & AuDHD surfaces (`BioCoachIOS`, `BioCoachWatch`):**
   - Keep the default Training view calm and 2-tap (Start Planned Day, Start Workout, Start 15-min MVS), revealing Meso Builder, Swift Charts Volume Landmarks, searchable SFR Exercise Picker/Substitutions, and Plate Calculator through progressive disclosure sheets.
   - Sync all new iOS interactive controls with `specs/feature-map.json` for exhaustive state/transition verification.

## Consequences

- Every hypertrophy planning, volume accounting, and autoregulation calculation runs 100% offline in pure Swift 6 and is covered by unit, property, and mutation tests.
- Zero proprietary APIs, cloud servers, or external dependencies are required.
- Existing `WorkoutSession` JSON history decodes without migration breakage.
