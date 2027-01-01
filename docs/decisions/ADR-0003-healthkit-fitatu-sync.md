# ADR-0003: Food is logged in Spindle; HealthKit brings everything else

- **Status:** Accepted, rewritten 2027-01-01
- **Date:** 2026-11-28

## Context
Spindle used to read daily food totals that Fitatu wrote to Apple Health, which needs a paid Fitatu plan and carries only energy and three macros. The owner wants food, including micronutrients, logged in Spindle without another health subscription.

## Decision
1. **Food log:** `FoodRepository` keeps foods and entries. Each entry keeps its own numbers, and a nutrient nobody stated is unknown, never zero.
2. **Sources:** Open Food Facts by barcode (only the barcode is sent), and Fitatu's Excel export for past days. Fitatu's private API is never used.
3. **No double counting:** on a day with food logged in Spindle, `HealthSnapshotMerger` uses only the food log. Other days keep what Apple Health has.
4. **HealthKit** stays the source for workouts, steps, sleep, resting heart rate and HRV. Workouts and active energy are merged per day so nothing counts twice.
5. **Reading and writing:** request read types behind explicit consent, show denied or partial data as it is, and write Spindle's own records back where HealthKit has a type, with provenance and duplicate-safe writes.

## Consequences
- No Fitatu plan is needed once past days are imported.
- Logging one item here on a day also tracked elsewhere shows only that item for the day.
- Open Food Facts is filled in by volunteers, so missing or impossible numbers ask for the label.
