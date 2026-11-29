# Feature: Training (`training`)

## What exists
- Quick starts for a full workout (`biocoach.training.startButton`) and a 15-minute Minimum Viable Session (`biocoach.training.startMVSButton`), disabled while history and saved plan load is in flight and preloading any kept or overridden target (`biocoach.training.activeTarget`). Starting MVS from a 3-set full target caps the active MVS draft target at 2 sets while keeping the original full target intact for Discard.
- Gym visit vs home workout toggle (`biocoach.training.gymVisitToggle`) so home sessions count zero gym visits (keeping `biocoach.training.costPerVisit` absent while `biocoach.training.monthlyFeeStepper` remains visible) and gym sessions count one toward monthly gym ROI.
- Set capture for load, reps, RIR, MMC, and tension (`biocoach.training.exerciseField`, `biocoach.training.loadStepper`, `biocoach.training.repsStepper`, `biocoach.training.rirStepper`, `biocoach.training.mmcStepper`, `biocoach.training.tensionStepper`, `biocoach.training.logSetButton`).
- Reversible set editing and removal (`biocoach.training.editingBanner`, `biocoach.training.editSetButton`, `biocoach.training.deleteSetButton`, `biocoach.training.undoDeleteButton`).
- Recovery feedback plus finish (`biocoach.training.sorenessStepper`, `biocoach.training.energyStepper`, `biocoach.training.finishButton`) with save-in-flight locking against conflicting edits or discard, a one-set recovery volume floor derived from the latest matching logged set count, and severe-recovery deload rounding that never exceeds logged load.
- Persisted history, persisted monthly gym fee control (`biocoach.training.monthlyFeeStepper`), strict half-open monthly gym cost per visit (`biocoach.training.costPerVisit`), and an explainable next-session target retained across re-entry (`biocoach.training.historyCount`, `biocoach.training.recommendationCard`).
- Keep or override load, reps, and set count (`biocoach.training.keepSuggestionButton`, `biocoach.training.keptBadge`, `biocoach.training.overrideButton`, `biocoach.training.overrideLoadStepper`, `biocoach.training.overrideRepsStepper`, `biocoach.training.overrideSetsStepper`, `biocoach.training.applyOverrideButton`, `biocoach.training.cancelOverrideButton`, `biocoach.training.overrideBadge`) with reverse paths that restore prior targets and badges on Cancel or Discard.
- Offline banner (`biocoach.training.offlineBanner`) retained across active logging and finished summary states, and recoverable history or saved-plan load error with Retry (`biocoach.training.errorBanner`, `biocoach.training.retryButton`) that blocks plan writes until Retry succeeds.

## How a user reaches it
- Deterministic UAT launches: `--biocoach-scenario training` (empty), `--biocoach-scenario trainingOffline`, or `--biocoach-scenario trainingError`.
- In-app navigation from the dashboard via `biocoach.root.trainingLink`, asserting `biocoach.training.title`.

## How to drive it
1. Launch `--biocoach-scenario training`, tap `biocoach.training.startButton`, toggle `biocoach.training.gymVisitToggle` off (home workout), log a set, and tap `biocoach.training.finishButton`; verify `biocoach.training.historyCount` and `biocoach.training.monthlyFeeStepper` appear while `biocoach.training.costPerVisit` stays absent at zero gym visits.
2. Start another workout (defaulting Gym visit on), adjust load and reps, tap `biocoach.training.logSetButton`, verify `biocoach.training.setRow` appears, test Edit (`biocoach.training.editingBanner`) -> Update Set, Delete -> `biocoach.training.undoDeleteButton`, set soreness to 4 or energy to 2, and tap `biocoach.training.finishButton`.
3. Verify `biocoach.training.monthlyFeeStepper` and `biocoach.training.costPerVisit` appear after a gym visit, adjust `biocoach.training.monthlyFeeStepper`, and confirm `biocoach.training.costPerVisit` updates and persists across screen re-entry.
4. Tap `biocoach.training.keepSuggestionButton` (`biocoach.training.keptBadge`), tap `biocoach.training.startMVSButton` to confirm the active MVS target caps sets at 2, then tap `biocoach.training.discardButton` and confirm the original kept plan and `biocoach.training.keptBadge` are restored.
5. Tap `biocoach.training.overrideButton`, then `biocoach.training.cancelOverrideButton` and confirm prior badges remain intact. Reopen override, adjust load, reps, and sets (`biocoach.training.overrideSetsStepper`), tap `biocoach.training.applyOverrideButton`, and verify `biocoach.training.overrideBadge` appears while the original reasoning stays visible.
6. Launch `--biocoach-scenario trainingOffline`, start a workout, log a set, tap `biocoach.training.finishButton`, and verify `biocoach.training.offlineBanner` remains visible on the finished summary state alongside history and next-session target.
7. Launch `--biocoach-scenario trainingError`, tap `biocoach.training.retryButton`, and verify the error banner clears and recovers cleanly.

## What usually lies
- A finish action that drops logged sets when persistence fails, or allows Discard to race with an in-flight save.
- A failed plan read masquerading as an absent snapshot, synthesizing a replacement target and overwriting the persisted gym fee or deload plan.
- Starting a workout before async history and plan loading finishes, or starting MVS from a kept 3-set full plan without capping active MVS sets to 2.
- Recommendations that increase working set count during recovery on a one-set session, round fractional severe-recovery deloads upward above logged load, double light loads, overflow high reps, add reps at 0 RIR, or revert a deload on screen re-entry.
- Starting the next workout without carrying forward the kept or overridden exercise, load, reps, and set count.
- Overrides that cannot adjust set count, hide the deterministic explanation, or drop prior badges on Cancel or Discard.
- Cost per visit counting home workouts as gym visits, showing cost per visit at zero gym visits, resetting the monthly fee to zero on reopen, or counting a session at the exact opening instant of next month (`period.end`).
- Offline Finish dropping `biocoach.training.offlineBanner` when returning to the summary state.
- Shame copy or a streak reset when a Minimum Viable Session is the only work logged.
