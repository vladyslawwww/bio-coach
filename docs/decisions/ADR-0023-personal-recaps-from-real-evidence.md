# ADR-0023: Personal Recaps from Real Evidence

- **Status:** Accepted
- **Date:** 2027-01-02
- **Decided by:** Owner (#173), details in #212

## Context
Periodic reviews feel hollow when padded to a fixed slide count or filled with unsupported comparisons. The owner approved calm, scene-backed recaps for weeks, months, quarters, years, and earned milestones where every page must earn its place.

## Decision
1. **Calendar boundaries and strict future exclusion.** `PersonalRecap` builds week, month, quarter (`Q1..Q4`), year, and earned milestone recaps from local history. Open periods stop at `referenceDate`; `available` prefers the current period and falls back to the immediately preceding completed period when the current period has nothing worth telling yet.
2. **No fixed page count.** Every candidate page returns `Page?` and is omitted when evidence is thin or comparisons lack a supported prior period. Empty recaps are omitted completely.
3. **Reuse existing engines and separate patterns from causes.** Pillar pages reuse `PillarCalendarEngine`, lift PRs reuse `ExerciseProgressAnalytics`, milestones reuse `ProgressMilestones`, body averages reuse `BodyWeightReview`, and patterns reuse `CausalityCorrelationEngine` with `isPattern = true` and explicit `"A pattern, not proof."` wording.
4. **Manual, accessible iPhone presentation and offline Clew parity.** `RecapsView` uses `SpindleStage`, horizontal evidence bars, segmented page progress, manual Back/Next controls (no forced auto-advance), Reduce Motion, and Dynamic Type. Clew reads the exact same offline recap facts via `get_recaps`.

## Alternatives rejected
- **Fixed four-page deck with filler cards:** violates the owner's decision that every page must say something specific and useful.
- **Auto-advancing story timers:** creates reading pressure and breaks calm AuDHD review; manual controls keep the reader in charge.
