# Spindle domain glossary

Use these exact terms and Swift type names across code, issues, PRs, and documentation. Do not invent synonyms.

| Term | Swift Type / Field | Definition |
| --- | --- | --- |
| **RIR** | `ExerciseSetLog.rir` | Reps in Reserve (0 to 10). `0` is muscular failure; `1 to 3` is the primary hypertrophy and strength stimulus zone. |
| **MMC** | `ExerciseSetLog.mindMuscleConnection` | Mind-Muscle Connection rating (1 to 5) measuring target muscle focus during a set. |
| **Mechanical Tension** | `ExerciseSetLog.perceivedTension` | Subjective perceived tension rating (1 to 5) on the target muscle during a set. |
| **Stimulus Quality** | `ExerciseSetLog.stimulusQuality` | Deterministic 0.0 to 1.0 score combining RIR proximity, MMC, and perceived tension. |
| **Minimum Viable Session (MVS)** | `WorkoutSession.isMinimumViableSession`, `TimeBudgetedMVSPlanner` | Time-budgeted workout session (planned by `TimeBudgetedMVSPlanner` from the minutes the user has) maximizing high-SFR working sets to protect Consistency without shame spirals. |
| **NEAT** | `DailyHealthSnapshot.steps`, `activeEnergyKcal` | Non-Exercise Activity Thermogenesis: daily walking steps and non-workout movement. |
| **Daily Snapshot** | `DailyHealthSnapshot` | Canonical merged record for a single local calendar day (`yyyy-MM-dd` id) across HealthKit, Watch, Fitatu, and manual inputs. |
| **Gym ROI** | `GymMembershipROI` | Financial return on gym membership: `monthlyFee / visitsInPeriod` (`costPerVisit`). |
| **Physique Score** | `CoachPillarScores.physique` | 0 to 100 score combining protein/macro adherence and hypertrophy stimulus quality. |
| **Longevity Score** | `CoachPillarScores.longevity` | 0 to 100 score combining sleep duration, bedtime regularity, cardio/HRV markers, and NEAT steps. |
| **Strength Score** | `CoachPillarScores.strength` | 0 to 100 score combining hard-set ratio (RIR <= 3), stimulus quality, and e1RM progression. |
| **Streak** | `ProgressMilestones.Streak` | Counts completed periods. One missed period preserves the run without credit. Two consecutive misses end it. Training uses the current weekly target (default one day), body check-ins count weekly, and other tracks count daily. |
| **Consistency Score** | `CoachPillarScores.consistency` | 0 to 100 ADHD-friendly momentum score rewarding showing up (including MVS) without cliff-drop streak resets. |
| **Readiness Score** | `CoachPillarScores.readiness` | 0 to 100 mind and recovery score combining mood, energy, stress, and sleep debt. |
| **Correlation Finding** | `CorrelationFinding` | Deterministic lagged behavioral relationship (e.g., bedtime > 23:00 -> next-day gym skip rate delta) with explicit `sampleSize` and `actionableNudge`. |
| **BYOK** | `BYOKPlatform` | Bring Your Own API Key. Provider keys are stored in Keychain. |
| **Vertical Slice** | GitHub label `type:slice` | Smallest independently testable end-to-end feature increment (domain + behavioral tests + adapter/UI) completable by one agent session. |
| **Volume Landmarks** | `VolumeLandmarks` (`mv`, `mev`, `mav`, `mrv`) | Weekly hard-set thresholds per muscle group: Maintenance Volume (MV), Minimum Effective Volume (MEV), Maximum Adaptive Volume (MAV), and Maximum Recoverable Volume (MRV). |
| **Mesocycle** | `MesocyclePlan` | Multi-week hypertrophy block (4 to 8 weeks) ramping target RIR from 3 down to 0 across accumulation weeks, followed by a deload week. |
| **SFR** | `ExerciseDefinition.stimulusToFatigueRatio` | Stimulus-to-Fatigue Ratio (1 to 5) measuring hypertrophy yield relative to systemic and joint fatigue for smart exercise selection and swaps. |
| **Set Technique** | `SetTechnique` | Hypertrophy execution modifier on `ExerciseSetLog` (`straight`, `myoRep`, `myoRepMatch`, `dropSet`, `lengthenedPartial`, `restPause`). |
| **Daily Routine** | `DailyRoutineConfig` | User-configurable Morning, Daytime, and Evening routine checklist with per-item cadences (such as daily weigh-ins and 14-day body measurements), automatic log detection, and zero-shame skips. |
| **Pillar Goal Calendar** | `PillarCalendarEngine` | Deterministic daily calendar of `met`, `partial`, `protected`, and `open` statuses across all five Spindle pillars for any month or date range. |
| **Glance** | `TodayGlance` | Today or tomorrow in the few facts a widget, notification or watch face needs: steps left, five goals, and water. |
| **Surface Action** | `SurfaceAction` | What a tap outside the app asks for: finish a step or log a bottle. |
| **Handoff** | `WatchHandoff` | What the iPhone tells the Watch: the coming days, recent exercises, rest length, and which Watch taps are already counted. |
| **Food** | `Food` | A product, loose food or cooked dish with facts per 100 g, 100 ml or serving. |
| **Food Entry** | `FoodEntry` | An amount of food eaten, with the numbers it had when logged. |
