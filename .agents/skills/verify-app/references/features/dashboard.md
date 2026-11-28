# Feature: Dashboard (`dashboard`)

## What exists
- Root title (`biocoach.root.title`) and five-pillar composite score (`biocoach.root.overallScore`).
- Contextual calm status banner (`biocoach.root.statusBanner`) for late-bedtime correlation, ADHD low-energy MVS nudge, offline mode, or sync error.
- ADHD 2-tap Quick Check-In (`biocoach.root.quickLogButton`), reverse-state Undo (`biocoach.root.undoLogButton`), and sync error Retry (`biocoach.root.retryButton`).

## How a user reaches it
- Default cold launch (`empty`), populated daily state (`populated`), or deterministic UAT launch via `--biocoach-scenario <empty|populated|lateBedtimeAlert|adhdLowEnergy|offline|error>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Sweep all declared scenarios with `./scripts/verify-ios-app.sh --sweep-scenarios`.
3. Drive interactive transitions with `agent-device` (in T3 Code) or XCUITest:
   - Tap `biocoach.root.quickLogButton` -> verify counter increments and `biocoach.root.undoLogButton` appears.
   - Tap `biocoach.root.undoLogButton` -> verify counter decrements back to 0 and Undo button hides (reverse state).
   - Launch `--biocoach-scenario error` -> tap `biocoach.root.retryButton` -> verify error banner clears and `biocoach.root.quickLogButton` returns.

## What usually lies
- Optimistic button counter that fails to expose a reverse state (Undo).
- Offline mode accidentally hiding deterministic scores or disabling local capture when no AI key is present.
- Guilt-inducing or overflowing copy under Dynamic Type XXL in `biocoach.root.statusBanner`.
