# ADR-0018: Five Pillars You Can Act On

- **Status:** Accepted
- **Date:** 2027-01-01
- **Decided by:** Owner (#174)

## Context
The pillars were Physique, Longevity, Strength, Consistency and Readiness. One workout counted in three of them and steps in two. Missing food, sleep or mood was scored as 50 of 100. One set filled Strength. Coach and the day screen used different formulas, so they could disagree.

## Decision
1. **Five pillars:** Food, Movement, Strength, Mind and Sleep. Each names something a person can do today. The five dyes and the symbol keep their order.
2. **One home per measure.** Whatever counts, counts in exactly one pillar. Supplements, caffeine and cardio minutes are shown but not counted until people can choose their own parts. A new feature names its pillar before it is built.
3. **Equal parts.** Parts of a pillar count the same, as in the American Heart Association's [Life's Essential 8](https://newsroom.heart.org/news/only-1-in-5-people-in-the-u-s-has-optimal-heart-health). This is a fair default, not a finding.
4. **Nothing is guessed.** A part counts only if it was logged in the last four weeks or measured that day.
5. **Results are shown, never scored:** weight, measurements, heart data, records and mood itself. A low mood fills Mind as much as a good one.
6. **One formula** (`PillarCalendarEngine`) for the day, widgets, Watch and Coach.

Defaults: 7,000 steps ([Ding 2025](https://pubmed.ncbi.nlm.nih.gov/40713949/)), 7 h of sleep and bed within an hour of the usual ([Windred 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC10782501/) on regularity), calories within a tenth of the target, and three working sets for a session. The hour, the tenth and the three sets are our judgement.

## Alternatives rejected
- **Keeping Consistency:** it counted the other four a second time.
- **Weights per measure:** no evidence supports exact numbers, and nobody could check them.
- **One overall score:** it hides which of the five needs attention.
