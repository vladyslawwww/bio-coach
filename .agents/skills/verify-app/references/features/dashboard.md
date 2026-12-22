# Feature: Dashboard (`dashboard`)

## What exists
- Root title (`biocoach.root.title`) and five pillar gauges with an overall score (`biocoach.root.overallScore`). Fresh installs explain that history is empty.
- Contextual calm status banner (`biocoach.root.statusBanner`) for late-bedtime sample wind-down, ADHD low-energy MVS nudge, offline mode, or sync error.
- ADHD 2-tap Quick Check-In (`biocoach.root.quickLogButton`), reverse-state Undo (`biocoach.root.undoLogButton`), and sync error Retry (`biocoach.root.retryButton`).
- Today's persisted activity plans show their current scheduled time and link back to Plan.

## How a user reaches it
- Default cold launch (`empty`), populated daily state (`populated`), or deterministic UAT launch via `--biocoach-scenario <empty|populated|todayPlannedActivity|lateBedtimeAlert|adhdLowEnergy|offline|error>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Sweep all declared scenarios with `./scripts/verify-ios-app.sh --sweep-scenarios`.
3. Drive interactive transitions with `agent-device` (in T3 Code) or XCUITest:
   - Tap `biocoach.root.quickLogButton` -> verify Checked in today and `biocoach.root.undoLogButton` appears.
   - Tap `biocoach.root.undoLogButton` -> verify Quick Check-In returns.
   - Launch `--biocoach-scenario error` -> tap `biocoach.root.retryButton` -> verify error banner clears and `biocoach.root.quickLogButton` returns.
   - Launch `--biocoach-scenario todayPlannedActivity` -> verify `biocoach.today.plannedActivity` shows the persisted workout time -> tap `biocoach.today.openPlan`.
   - Launch `--biocoach-scenario releaseProof` in DEBUG, tap Continue on intake, and verify Today shows the incomplete synthetic week and the in-memory status banner. After recovery and training, return here to review the same week; importing the late Fitatu day updates this review.

   - Tap Inspect Data in the populated scenario, verify the empty pattern state, and tap Done. Repeat in the late-bedtime scenario and verify six sample day pairs.

## What usually lies
- Optimistic button counter that fails to expose a reverse state (Undo).
- Offline mode accidentally hiding deterministic scores or disabling local capture when no AI key is present.
- Guilt-inducing or overflowing copy under Dynamic Type XXL in `biocoach.root.statusBanner`.
