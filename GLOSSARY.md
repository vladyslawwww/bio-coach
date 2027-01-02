# Spindle domain glossary

Use these exact terms and Swift type names across code, issues, PRs, and documentation. Do not invent synonyms.

| Term | Swift Type / Field | Definition |
| --- | --- | --- |
| **RIR** | `ExerciseSetLog.rir` | Reps in Reserve (0 to 10). `0` is muscular failure; `1 to 3` is the primary hypertrophy and strength stimulus zone. |
| **MMC** | `ExerciseSetLog.mindMuscleConnection` | Mind-Muscle Connection rating (1 to 5) measuring target muscle focus during a set. |
| **Mechanical Tension** | `ExerciseSetLog.perceivedTension` | Subjective perceived tension rating (1 to 5) on the target muscle during a set. |
| **Stimulus Quality** | `ExerciseSetLog.stimulusQuality` | Deterministic 0.0 to 1.0 score combining RIR proximity, MMC, and perceived tension. |
| **Minimum Viable Session (MVS)** | `WorkoutSession.isMinimumViableSession`, `TimeBudgetedMVSPlanner` | Time-budgeted workout session (planned by `TimeBudgetedMVSPlanner` from the minutes the user has) maximizing high-SFR working sets to keep training regular without shame spirals. |
| **NEAT** | `DailyHealthSnapshot.steps`, `activeEnergyKcal` | Non-Exercise Activity Thermogenesis: daily walking steps and non-workout movement. |
| **Daily Snapshot** | `DailyHealthSnapshot` | Canonical merged record for a single local calendar day (`yyyy-MM-dd` id) across HealthKit, Watch, Fitatu, and manual inputs. |
| **Gym ROI** | `GymMembershipROI` | Financial return on gym membership: `monthlyFee / visitsInPeriod` (`costPerVisit`). |
| **Pillar** | `PillarKind` | One of five things Spindle helps with: Food, Movement, Strength, Mind, Sleep. |
| **Result** | `BodyGoal` | The change someone wants in weight or waist, with a target and a weekly pace. `GoalPlan` holds its limits. |
| **Next Step** | `NextStep`, `NextAction` | The one thing the day asks for now, in the same words on iPhone, widgets and Watch. |
| **Suggestion** | `Suggestion`, `SuggestionMemory` | One change to a setting, with the numbers behind it. It is tried, refused or undone by the person, never applied on its own. |
| **Scene** | `SpindleScene` | The picture of a next action, drawn with five threads and one light on the sky of that minute (`SpindleSky`). |
| **Part** | `PillarPart` | One thing that fills a pillar, such as protein or hours of sleep. Parts of a pillar count the same, and only tracked parts count. |
| **Milestone** | `ProgressMilestones` | Cumulative progress for workouts, body goals, lifts, steps, and recorded on-foot distance, with pace-based date ranges and permanent earned milestones replacing streaks. |
| **Personal Recap** | `PersonalRecap` | Evidence-backed calendar week, month, quarter, year, and earned milestone summaries with no fixed page count; patterns are distinguished from causes. |
| **Correlation Finding** | `CorrelationFinding` | Deterministic lagged behavioral relationship (e.g., bedtime > 23:00 -> next-day gym skip rate delta) with explicit `sampleSize` and `actionableNudge`. |
| **Clew** | `SpindleClew`, `ClewHarnessStore` | The AI chat in Spindle, which can read and change everything in the app. An old word for a ball of thread, and the origin of "clue". It is said the same way. |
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
