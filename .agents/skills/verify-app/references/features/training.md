# Feature: Training (`training`)

## What exists
- Quick starts for a full workout (`biocoach.training.startButton`) and a 15-minute Minimum Viable Session (`biocoach.training.startMVSButton`), disabled while history and saved plan load is in flight and preloading any kept or overridden target (`biocoach.training.activeTarget`).
- Gym visit vs home workout toggle (`biocoach.training.gymVisitToggle`) so home MVS sessions count zero gym visits while gym sessions count one toward monthly gym ROI.
- Set capture for load, reps, RIR, MMC, and tension (`biocoach.training.exerciseField`, `biocoach.training.loadStepper`, `biocoach.training.repsStepper`, `biocoach.training.rirStepper`, `biocoach.training.mmcStepper`, `biocoach.training.tensionStepper`, `biocoach.training.logSetButton`).
- Reversible set editing and removal (`biocoach.training.editingBanner`, `biocoach.training.editSetButton`, `biocoach.training.deleteSetButton`, `biocoach.training.undoDeleteButton`).
- Recovery feedback plus finish (`biocoach.training.sorenessStepper`, `biocoach.training.energyStepper`, `biocoach.training.finishButton`) with save-in-flight locking against conflicting edits or discard, and a one-set recovery volume floor derived from the latest matching logged set count.
- Persisted history, persisted monthly gym fee control (`biocoach.training.monthlyFeeStepper`), strict half-open monthly gym cost per visit (`biocoach.training.costPerVisit`), and an explainable next-session target retained across re-entry (`biocoach.training.historyCount`, `biocoach.training.recommendationCard`).
- Keep or override load, reps, and set count (`biocoach.training.keepSuggestionButton`, `biocoach.training.keptBadge`, `biocoach.training.overrideButton`, `biocoach.training.overrideLoadStepper`, `biocoach.training.overrideRepsStepper`, `biocoach.training.overrideSetsStepper`, `biocoach.training.applyOverrideButton`, `biocoach.training.cancelOverrideButton`, `biocoach.training.overrideBadge`) with reverse paths that restore prior targets and badges on Cancel or Discard.
- Offline banner (`biocoach.training.offlineBanner`) and recoverable history error with Retry (`biocoach.training.errorBanner`, `biocoach.training.retryButton`).

## How a user reaches it
- Deterministic UAT launches: `--biocoach-scenario training` (empty), `--biocoach-scenario trainingOffline`, or `--biocoach-scenario trainingError`.
- In-app navigation from the dashboard via `biocoach.root.trainingLink`, asserting `biocoach.training.title`.

## How to drive it
1. Launch `--biocoach-scenario training`, tap `biocoach.training.startButton`, verify `biocoach.training.gymVisitToggle` is visible.
2. Adjust load and reps, then tap `biocoach.training.logSetButton` and verify `biocoach.training.setRow` appears.
3. Tap `biocoach.training.editSetButton`, confirm `biocoach.training.editingBanner` and `biocoach.training.setRow` stay visible, adjust reps, and tap `biocoach.training.logSetButton` (`Update Set`) to verify the row updates. Tap `biocoach.training.deleteSetButton`, then `biocoach.training.undoDeleteButton` to prove the reverse state.
4. Set soreness to 4 or energy to 2, tap `biocoach.training.finishButton`, and verify the target respects the one-set floor (never increases logged working volume) while the explanation names the recovery signal.
5. Verify `biocoach.training.monthlyFeeStepper` and `biocoach.training.costPerVisit` appear in the History section, and verify configured monthly fee persists across screen re-entry.
6. Tap `biocoach.training.keepSuggestionButton` (`biocoach.training.keptBadge`), tap `biocoach.training.startButton`, tap `biocoach.training.logSetButton`, then tap `biocoach.training.discardButton` and confirm the suspended plan and `biocoach.training.keptBadge` are restored.
7. Tap `biocoach.training.overrideButton`, then `biocoach.training.cancelOverrideButton` and confirm prior badges remain intact. Reopen override, adjust load, reps, and sets (`biocoach.training.overrideSetsStepper`), tap `biocoach.training.applyOverrideButton`, and verify `biocoach.training.overrideBadge` appears while the original reasoning stays visible.
8. Tap `biocoach.training.startButton` and verify `biocoach.training.activeTarget` carries forward the chosen exercise, load, reps, and set count.
9. Launch `--biocoach-scenario trainingError`, tap `biocoach.training.retryButton`, and verify the banner clears.

## What usually lies
- A finish action that drops logged sets when persistence fails, or allows Discard to race with an in-flight save.
- Starting a workout before async history and plan loading finishes, creating an untargeted draft raced by late load completion.
- Recommendations that increase working set count during recovery on a one-set session, double light loads, overflow high reps, add reps at 0 RIR, or revert a deload on screen re-entry.
- Starting the next workout without carrying forward the kept or overridden exercise, load, reps, and set count.
- Overrides that cannot adjust set count, hide the deterministic explanation, or drop prior badges on Cancel or Discard.
- Cost per visit counting home MVS workouts as gym visits, resetting the monthly fee to zero on reopen, or counting a session at the exact opening instant of next month (`period.end`).
- Shame copy or a streak reset when a Minimum Viable Session is the only work logged.
