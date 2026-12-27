# Feature: Training (`training`)

## What exists
- Quick starts for a full workout (`biocoach.training.startButton`) and a 15-minute Minimum Viable Session (`biocoach.training.startMVSButton`).
- Set capture for load, reps, RIR, MMC, and tension (`biocoach.training.exerciseField`, `biocoach.training.loadStepper`, `biocoach.training.repsStepper`, `biocoach.training.rirStepper`, `biocoach.training.mmcStepper`, `biocoach.training.tensionStepper`, `biocoach.training.logSetButton`).
- Reversible set editing and removal (`biocoach.training.editSetButton`, `biocoach.training.deleteSetButton`, `biocoach.training.undoDeleteButton`).
- Recovery feedback plus finish (`biocoach.training.sorenessStepper`, `biocoach.training.energyStepper`, `biocoach.training.pumpStepper`, `biocoach.training.jointPainStepper`, `biocoach.training.workloadStepper`, `biocoach.training.finishButton`).
- Hypertrophy mesocycle block card, Meso Builder sheet, weekly MV/MEV/MAV/MRV Volume Landmarks chart, searchable SFR Exercise Catalog/Swap sheet, set technique picker, and Barbell Plate Calculator (`biocoach.training.mesoCard`, `biocoach.training.mesoBuilderButton`, `biocoach.training.startPlannedButton`, `biocoach.training.advanceWeekButton`, `biocoach.training.volumeLandmarksButton`, `biocoach.training.exercisePickerButton`, `biocoach.training.plateCalcButton`, `biocoach.training.techniquePicker`).
- Persisted history, gym cost per visit, and an explainable next-session target (`biocoach.training.historyCount`, `biocoach.training.costPerVisit`, `biocoach.training.recommendationCard`).
- Keep or override the suggestion (`biocoach.training.keepSuggestionButton`, `biocoach.training.overrideButton`, `biocoach.training.applyOverrideButton`, `biocoach.training.cancelOverrideButton`).
- Offline banner (`biocoach.training.offlineBanner`) and recoverable history error with Retry (`biocoach.training.errorBanner`, `biocoach.training.retryButton`).

## How a user reaches it
- Deterministic UAT launches: `--biocoach-scenario training` (empty), `--biocoach-scenario trainingOffline`, or `--biocoach-scenario trainingError`.
- In-app navigation from the dashboard once the parent integration wires `TrainingView()` into the app shell.

## How to drive it
1. Launch `--biocoach-scenario training`, tap `biocoach.training.startButton`.
2. Adjust load and reps, then tap `biocoach.training.logSetButton` and verify `biocoach.training.setRow` appears.
3. Tap `biocoach.training.editSetButton`, change reps, and verify the row updates. Tap `biocoach.training.deleteSetButton`, then `biocoach.training.undoDeleteButton` to prove the reverse state.
4. Set soreness to 4 or energy to 2, tap `biocoach.training.finishButton`, and verify the target lowers volume while the explanation names the recovery signal.
5. Tap `biocoach.training.overrideButton`, change load, tap `biocoach.training.applyOverrideButton`, and verify the card marks the target as overridden while the original reasoning stays visible.
6. Launch `--biocoach-scenario trainingError`, tap `biocoach.training.retryButton`, and verify the banner clears.
7. In the DEBUG `releaseProof` week:
   - Open Training, start a workout, and select the synthetic gym machine. Goblet Squat has no machine-specific history; verify its calibration guidance.
   - Open "Create an exercise option" and tap "Suggest with approved coach". Verify the synthetic Gemini failure leaves manual exercise entry available, then close the editor.
   - Return to Goblet Squat, log a calibration set, tap "Show revised remainder", then Finish Workout. Verify the saved session is shortened and appears in the same synthetic weekly review.

## What usually lies
- A finish action that drops logged sets when persistence fails instead of keeping the draft.
- Recommendations that add load after a high RIR set or after soreness and low energy.
- Overrides that hide the deterministic explanation, or "Keep" actions that do not change state.
- Cost per visit counting sessions outside the current month.
- Shame copy or a streak reset when a Minimum Viable Session is the only work logged.
