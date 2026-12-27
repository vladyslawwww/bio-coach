# Feature: Health (`health`)

## What exists
- Health screen title (`biocoach.health.title`) and summary metrics: steps (`biocoach.health.stepsMetric`), active energy (`biocoach.health.energyMetric`), sleep (`biocoach.health.sleepMetric`), heart rate / HRV (`biocoach.health.heartMetric`), and nutrition (`biocoach.health.nutritionMetric`).
- Fitatu provenance badge (`biocoach.health.fitatuBadge`) highlighting nutrition synced from Fitatu via Apple HealthKit.
- Three-step setup (`biocoach.health.openSetup`) for Apple Health access, Fitatu linking, and missing metrics, with a limited-access banner (`biocoach.health.permissionBanner`).
- Contextual status banner (`biocoach.health.statusBanner`) for offline mode or sync paused alert, with retry recovery button (`biocoach.health.retryButton`).
- Local-first daily check-in (mood, energy, stress, nutrition) with save (`biocoach.health.saveButton`), edit (`biocoach.health.editButton`), cancel edit (`biocoach.health.cancelEditButton`), delete (`biocoach.health.deleteButton`), and undo delete (`biocoach.health.undoDeleteButton`).
- Portable backup entry (`biocoach.health.backupOpen`) exports and imports user-authored profile answers, settings, daily check-ins, training logs and plans, gyms, equipment, and exercises. The user separately opts into progress photos and equipment photos, and can keep the phone copy or choose the imported copy for each divergent record.

## How a user reaches it
- Tap the "Health" tab in the bottom tab bar, or launch deterministically via `--biocoach-scenario <healthEmpty|healthPopulated|healthPermissionNotDetermined|healthPermissionDenied|healthOffline|healthError>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Launch with `--biocoach-scenario healthPermissionNotDetermined`. Open Health Setup and tap Choose Apple Health Access. Verify the Fitatu linking step appears, continue to the missing-data guidance, then tap Done and check the imported metrics. Relaunch and repeat with Skip for Now. Verify the metrics stay blank and that manual check-ins and CSV import remain available.
3. Launch with `--biocoach-scenario healthPopulated`:
   - Tap `biocoach.health.saveButton` -> verify check-in saved and `biocoach.health.editButton` and `biocoach.health.deleteButton` appear.
   - Tap `biocoach.health.editButton` -> verify editing mode with `biocoach.health.cancelEditButton`.
   - Tap `biocoach.health.cancelEditButton` -> verify reverse state returns to saved check-in.
   - Tap `biocoach.health.deleteButton` -> verify check-in deleted and `biocoach.health.undoDeleteButton` appears.
   - Tap `biocoach.health.undoDeleteButton` -> verify reverse state restores saved check-in.
4. Launch with `--biocoach-scenario healthError` -> tap `biocoach.health.retryButton` -> verify error banner clears and metrics refresh.
5. In the DEBUG `releaseProof` week, open Health -> Import Fitatu CSV. The importer opens with one synthetic 08.10.2025 row for the previously incomplete day. Import it and verify the weekly review is marked updated; the import uses the production CSV parser and in-memory nutrition repository.
6. Open `biocoach.health.backupOpen`:
   - Verify progress photos and equipment photos start off, then export with both off and on. Each saved file contains only the selected photo classes.
   - Import a synthetic archive with a new record, a duplicate, and a divergent same-ID record. Verify the new record is restored, the duplicate appears once, and the phone copy remains usable until either `biocoach.backup.keepLocal` or `biocoach.backup.useImported` is selected.
   - Reimport the same file after closing and reopening the screen. Verify completed records are skipped and any unresolved conflict returns for review.
   - Verify manual daily check-ins restore mood, sleep, and manually entered nutrition while measured health values and Fitatu or Apple Health records stay out of the archive.

## What usually lies
- Querying HealthKit without explicit read authorization prompt.
- Losing heart metrics (RHR/HRV) or dropping Fitatu nutrition provenance during deduplication.
- Delete operations that fail to provide a reversible undo state.
- Crashing when health data is partially missing or permission is denied.
- Exporting Apple Health/Fitatu raw records, source permissions, provider credentials, or calendar-linked state in a local backup.
