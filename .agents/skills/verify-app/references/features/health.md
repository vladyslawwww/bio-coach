# Feature: Health (`health`)

## What exists
- Health tab entry button (`biocoach.tab.health`) in the root tab bar switching from Dashboard to Health.
- Health screen title (`biocoach.health.title`) and summary metrics: steps (`biocoach.health.stepsMetric`), active energy (`biocoach.health.energyMetric`), sleep (`biocoach.health.sleepMetric`), heart rate / HRV (`biocoach.health.heartMetric`), and nutrition (`biocoach.health.nutritionMetric`). Missing readings display a dash placeholder rather than fabricated zeros; genuine measured zero displays `0`.
- Fitatu provenance badge (`biocoach.health.fitatuBadge`) highlighting nutrition synced from Fitatu via Apple HealthKit (`Fitatu via HealthKit` when pure Fitatu, or `Fitatu + Health` / `Fitatu + Manual` with per-nutrient provenance labels when sources are mixed).
- Explicit Apple HealthKit permission request prompt (`biocoach.health.requestAuthButton`) and graceful permission denied / unavailable banner (`biocoach.health.permissionBanner`).
- Contextual status banner (`biocoach.health.statusBanner`) for offline mode or sync paused alert, with retry recovery button (`biocoach.health.retryButton`).
- Local-first manual daily check-in always usable regardless of HealthKit consent status or sync errors, with mood (`biocoach.health.moodStepper`), energy (`biocoach.health.energyStepper`), stress (`biocoach.health.stressStepper`), and optional locale-aware validated manual nutrition inputs (`biocoach.health.caloriesField`, `biocoach.health.proteinField`, `biocoach.health.carbsField`, `biocoach.health.fatField`) persisted separately via SwiftData with save (`biocoach.health.saveButton`), edit (`biocoach.health.editButton`), cancel edit (`biocoach.health.cancelEditButton`), delete (`biocoach.health.deleteButton`), and undo delete (`biocoach.health.undoDeleteButton`).

## How a user reaches it
- Tap the Health tab (`biocoach.tab.health`) in the bottom tab bar from Dashboard, or launch deterministically in DEBUG builds via `--biocoach-scenario <healthEmpty|healthPopulated|healthPermissionNotDetermined|healthPermissionDenied|healthOffline|healthError>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Launch with `--biocoach-scenario empty` -> tap `biocoach.tab.health` -> verify switching from Dashboard into the Health screen.
3. Launch with `--biocoach-scenario healthPermissionNotDetermined`:
   - Verify manual check-in controls (`moodStepper`, `energyStepper`, `stressStepper`, `caloriesField`, `proteinField`, `carbsField`, `fatField`, `saveButton`) work independently before connecting Apple Health (`Save` -> `Edit`/`Delete` -> `Undo`).
   - Tap `biocoach.health.requestAuthButton` -> verify transition to `populated` (or `checkInSaved` if a manual check-in was already saved) with Fitatu badge.
4. Launch with `--biocoach-scenario healthPopulated`:
   - Adjust all ratings (`moodStepper`, `energyStepper`, `stressStepper`) and enter manual nutrition (`caloriesField`, `proteinField`, `carbsField`, `fatField`) -> tap `biocoach.health.saveButton` -> verify `checkInSaved` with `biocoach.health.editButton` and `biocoach.health.deleteButton`.
   - Tap `biocoach.health.editButton` -> verify `editingCheckIn` with `biocoach.health.cancelEditButton` -> tap Cancel -> verify unsaved draft changes revert and state returns to `checkInSaved`.
   - Tap `biocoach.health.deleteButton` -> verify `checkInDeleted` preserves imported HealthKit metrics and `biocoach.health.fitatuBadge` while showing `biocoach.health.undoDeleteButton`.
   - Tap `biocoach.health.undoDeleteButton` -> verify manual check-in restores cleanly to `checkInSaved`.
5. Launch with `--biocoach-scenario healthError`:
   - Verify manual check-in controls remain usable while the sync error banner is visible (`Save` -> `Edit`/`Delete` -> `Undo`).
   - Tap `biocoach.health.retryButton` -> verify error banner clears and imported metrics load into `populated` (or `checkInSaved`).

## What usually lies
- Querying HealthKit before the read-authorization prompt completes, swallowing retryable HealthKit errors, or reading write status (`authorizationStatus(for:)`) for read-only permissions.
- Dropping available non-Fitatu nutrients when Fitatu only supplies partial macros, or rendering missing nutrients as `0` instead of a dash placeholder.
- Blocking manual check-ins behind HealthKit permission prompts or sync error banners.
- Losing decimal precision on mood-only edits, dropping decimal-comma inputs, or failing to reset day-scoped state on midnight rollover.
