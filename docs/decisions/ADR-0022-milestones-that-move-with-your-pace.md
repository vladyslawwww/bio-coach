# ADR-0022: Milestones That Move with Your Pace

- **Status:** Accepted
- **Date:** 2027-01-02
- **Decided by:** Owner (#173), details in #211

## Context
Streaks break after missed days and punish normal gaps. The owner asked to replace streaks with cumulative milestones whose estimated arrival dates adapt to recent pace.

## Decision
1. **Replace streaks across analytics, UI, and Clew.** Remove `ProgressMilestones.Streak`, `RecentPeriodsView`, and `ProgressMilestonesSheet`. Earned milestones never reset across breaks.
2. **Track only what recorded data supports, keeping units separate.**
   - Workouts: distinct local days with non-warmup sets (`workouts`).
   - Body goals: active weight (`kg`) or waist (`cm`) goal with readings.
   - Top lifts: up to two most-logged lifts with non-warmup load (`kg`).
   - Walking: Apple Health / snapshot steps (`steps`) and recorded on-foot `ConditioningSession` distance (`km`) stay separate so stride length is never guessed.
3. **Estimate date ranges from recent pace, never fabricated.**
   - Cumulative tracks use an 8-week window; uneven weeks widen only the later bound so slower weeks never pull the early date forward.
   - Body goals and lifts use recent trend slope diluted by silence up to `referenceDate`.
   - Thin evidence, long gaps, or flat/reversed progress leave `expectedDates` open (`nil`).
4. **One source of truth offline.** `MilestonesView` and Clew's `get_progress` tool read the same `ProgressMilestones` report.

## Alternatives rejected
- **Converting steps to kilometres:** stride length varies and hides whether distance was actually measured.
- **Keeping streaks alongside milestones:** duplicates progress language and reintroduces broken-run framing.
