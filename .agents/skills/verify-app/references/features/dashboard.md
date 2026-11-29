# Feature: Dashboard (`dashboard`)

## What exists
- Root title (`biocoach.root.title`) and five pillar gauges with an overall score (`biocoach.root.overallScore`). Fresh installs explain that history is empty.
- Contextual calm status banner (`biocoach.root.statusBanner`) for late-bedtime sample wind-down, ADHD low-energy MVS nudge, offline mode, or sync error.
- ADHD 2-tap Quick Check-In (`biocoach.root.quickLogButton`), reverse-state Undo (`biocoach.root.undoLogButton`), and sync error Retry (`biocoach.root.retryButton`).

## How a user reaches it
- Default cold launch (`empty`), populated daily state (`populated`), or deterministic UAT launch via `--biocoach-scenario <empty|populated|lateBedtimeAlert|adhdLowEnergy|offline|error>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Sweep all declared scenarios with `./scripts/verify-ios-app.sh --sweep-scenarios`.
3. Drive interactive transitions with `agent-device` (in T3 Code) or XCUITest:
   - Tap `biocoach.root.quickLogButton` -> verify Checked in today and `biocoach.root.undoLogButton` appears.
   - Tap `biocoach.root.undoLogButton` -> verify Quick Check-In returns.
   - Launch `--biocoach-scenario error` -> tap `biocoach.root.retryButton` -> verify error banner clears and `biocoach.root.quickLogButton` returns.

   - Tap Inspect Data in the populated scenario, verify the empty pattern state, and tap Done. Repeat in the late-bedtime scenario and verify six sample day pairs.

## What usually lies
- Optimistic button counter that fails to expose a reverse state (Undo).
- Offline mode accidentally hiding deterministic scores or disabling local capture when no AI key is present.
- Guilt-inducing or overflowing copy under Dynamic Type XXL in `biocoach.root.statusBanner`.

## Daily Coach

### What exists

- The Daily Coach sheet shows one action from local scores, or a check-in prompt when history is empty.
- Explain on Device uses Apple Intelligence where available. The local action stays visible when the model is unavailable.
- OpenAI Settings accepts a device-only Keychain key. Send Score Bands to OpenAI gives consent for one request and shares the five low, medium, or high score bands.

### How a user reaches it

Tap Daily Coach (`biocoach.root.coachButton`). Expand OpenAI Settings (`biocoach.coach.openAISettings`) in the sheet.

### How to drive it

1. Launch `empty` and open Daily Coach. Verify the check-in prompt. OpenAI Settings can save a key, and sending requires score history.
2. Relaunch with `--biocoach-scenario coachOffline`. Open Daily Coach, record the local action, and tap Explain on Device. Verify the unavailable message and the same local action. Tap Done and reopen.
3. Expand OpenAI Settings and tap Send Score Bands to OpenAI. Verify the key-required status. For field transitions, enter `sample-key` in the secure field. Tap Save Key and verify the saved status, cleared field, and Remove Key action.
4. Tap Send Score Bands to OpenAI. Verify the offline status and the same local action. Tap Remove Key and verify the removed status. Tap Send Score Bands to OpenAI again and check that the key-required status returns.
5. Use `populated` on a clean test simulator to verify the production Keychain path. Save a dummy key, reopen the sheet, replace the key and remove it. Use the `coachOffline` fixture for network failure checks.

### What usually lies

- Saving a key accidentally grants consent or sends a request.
- Unavailable providers or failures hide the local action.
- Removing a key changes the label while leaving the saved credential available.
- The `coachOffline` fixture keeps dummy keys in memory for the open sheet and uses a failing transport. It makes no network calls.
