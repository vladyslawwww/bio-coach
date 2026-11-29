# Feature: Health (`health`)

## What exists
- Health screen title (`biocoach.health.title`) and summary metrics: steps (`biocoach.health.stepsMetric`), active energy (`biocoach.health.energyMetric`), sleep (`biocoach.health.sleepMetric`), heart rate / HRV (`biocoach.health.heartMetric`), and nutrition (`biocoach.health.nutritionMetric`). Missing readings display a dash placeholder rather than fabricated zeros.
- Fitatu provenance badge (`biocoach.health.fitatuBadge`) highlighting nutrition synced from Fitatu via Apple HealthKit.
- Explicit Apple HealthKit permission request prompt (`biocoach.health.requestAuthButton`) and graceful permission denied / unavailable banner (`biocoach.health.permissionBanner`).
- Contextual status banner (`biocoach.health.statusBanner`) for offline mode or sync paused alert, with retry recovery button (`biocoach.health.retryButton`).
- Local-first manual daily check-in with mood (`biocoach.health.moodStepper`), energy (`biocoach.health.energyStepper`), stress (`biocoach.health.stressStepper`), and optional manual nutrition inputs (`biocoach.health.caloriesField`, `biocoach.health.proteinField`, `biocoach.health.carbsField`, `biocoach.health.fatField`) persisted separately via SwiftData with save (`biocoach.health.saveButton`), edit (`biocoach.health.editButton`), cancel edit (`biocoach.health.cancelEditButton`), delete (`biocoach.health.deleteButton`), and undo delete (`biocoach.health.undoDeleteButton`).

## How a user reaches it
- Tap the "Health" tab in the bottom tab bar, or launch deterministically in DEBUG builds via `--biocoach-scenario <healthEmpty|healthPopulated|healthPermissionNotDetermined|healthPermissionDenied|healthOffline|healthError>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Launch with `--biocoach-scenario healthPermissionNotDetermined` -> tap `biocoach.health.requestAuthButton` -> verify transition to `populated` with Fitatu badge and check-in form.
3. Launch with `--biocoach-scenario healthPopulated`:
   - Adjust ratings (`biocoach.health.moodStepper`) or enter manual nutrition (`biocoach.health.caloriesField`) -> tap `biocoach.health.saveButton` -> verify `checkInSaved` with `biocoach.health.editButton` and `biocoach.health.deleteButton`.
   - Tap `biocoach.health.editButton` -> verify `editingCheckIn` with `biocoach.health.cancelEditButton` -> tap Cancel -> verify unsaved draft changes revert and state returns to `checkInSaved`.
   - Tap `biocoach.health.deleteButton` -> verify `checkInDeleted` preserves imported HealthKit metrics and `biocoach.health.fitatuBadge` while showing `biocoach.health.undoDeleteButton`.
   - Tap `biocoach.health.undoDeleteButton` -> verify manual check-in restores cleanly to `checkInSaved`.
4. Launch with `--biocoach-scenario healthError` -> tap `biocoach.health.retryButton` -> verify error banner clears and imported metrics load into `populated`.

## What usually lies
- Querying HealthKit before the read-authorization prompt completes or reading write status (`authorizationStatus(for:)`) for read-only permissions.
- Inventing steps/sleep/heart defaults or rendering absent metrics as `0` when HealthKit data is missing or partial.
- Deleting the entire day snapshot and hiding imported HealthKit metrics instead of removing only the manual check-in record.
- Hardcoding dates or UTC day keys instead of deriving local calendar day ranges from an injectable clock.
