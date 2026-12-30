# ADR-0014: Selectable 3D anatomy and sourced comparisons

- Status: Accepted
- Date: 2026-12-28
- Decided by: Project owner
- Issue: #120

## Context

Initial 3D workout analytics displayed only aggregate data charts and filters. That left muscle-group deep dives without an interactive body representation linked to training history, risked presenting goal physique previews as predictive, and left population percentile provenance unconstrained.

## Decision

1. **Selectable 3D anatomy:** Muscle-group deep dives must provide an interactive front and back 3D anatomy figure covering the 14 tracked muscle groups, with accessible selection tied directly to logged working sets. Standalone charts or filter chips are not substitutes.
2. **Illustrative goal previews:** Switching to Goal preview displays a one-week projected weight computed from the latest logged weigh-in and an explicit user-chosen weekly weight goal, while 3D figure contour and proportion previews are adjusted via temporary preview measurement overrides (body fat %, waist, chest, and biceps) with a reset control. Both must be clearly labeled as illustrative approximations, not predictions.
3. **Sourced, protocol-compatible comparisons:** Population and strength comparisons must cite a verified local dataset and match its measurement protocol. Waist percentiles use weighted NHANES 2017-2018 age and sex cohorts after method confirmation. Competition comparisons use the deduplicated 2025 OpenIPF raw tested full-power archive (25,035 entries, no athlete identifiers).
4. **Suppress unsupported rankings:** Ordinary workout logs do not establish a sanctioned competition lift or equipment protocol, so automated strength percentile rankings for unvalidated gym sets remain suppressed.

## Alternatives rejected

- **Chart-only muscle breakdown:** Rejected because bar charts do not give quick visual spatial feedback on trained regions.
- **Unsourced or estimated strength percentiles:** Rejected because mixing informal gym sets with unverified norms produces misleading feedback.

## Consequences

- `Apps/BioCoachIOS/AGENTS.md` enforces these constraints for future UI work.
- Deterministic unit tests (`TrainingMuscleProgressTests`, `BodyMetricPercentileReferenceTests`, `CompetitionArchiveTests`) lock muscle filtering, cohort cutoffs, and OpenIPF archive behavior.
