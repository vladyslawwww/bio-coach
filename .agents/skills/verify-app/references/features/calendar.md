# Feature: Calendar Planning (`calendar`)

## What exists
- Production navigation from Dashboard via the `Plan` tab and `Plan Gym & Walk` button (`biocoach.root.openCalendarButton`).
- Calendar planning title (`biocoach.calendar.title`) and calm status banner (`biocoach.calendar.statusBanner`) for permission prompts, denied/restricted/empty states, MVS/no-fit explanations, offline mode, sync errors, and persistence feedback.
- Explicit permission prompt (`biocoach.calendar.requestAccessButton`), sync retry (`biocoach.calendar.retryButton`), and manual refresh (`biocoach.calendar.refreshButton` on ready/denied/restricted/emptyCalendars) wired to `CalendarSyncCoordinator` and `EventKitCalendarDataSource` (or deterministic `InMemoryCalendarDataSource` in DEBUG scenarios), plus automatic refresh on tab entry, scene foregrounding, and `EKEventStoreChanged`.
- Multi-calendar picker (`biocoach.calendar.pickerSection`, `biocoach.calendar.toggleCalendarButton` for primary Work, `biocoach.calendar.secondaryToggleCalendarButton` for secondary Personal) that refetches busy windows and dynamically recomputes slots.
- Computed non-overlapping Gym / 15-min MVS recommendation card (`biocoach.calendar.slotCard`) and Walk recommendation card (`biocoach.calendar.walkSlotCard`) driven by `CalendarSlotPlanner`.
- Persisted scheduling actions (`biocoach.calendar.scheduleButton`, `biocoach.calendar.scheduleWalkButton`, `biocoach.calendar.mvsFallbackButton`) backed by `PlannedActivityRepositoryProtocol` (`FilePlannedActivityRepository` in production, `InMemoryPlannedActivityRepository` in scenarios).
- Always-reachable timed manual planning (`biocoach.calendar.manualPlanButton`) with stable inputs for activity (`biocoach.calendar.manualActivityPicker`), start hour (`biocoach.calendar.manualStartStepper`), and duration (`biocoach.calendar.manualDurationPicker`, fixed at 15 min when `15m MVS` is selected).
- Persisted local plans list (`biocoach.calendar.savedPlansList`), per-block delete (`biocoach.calendar.deleteBlockButton`), and reversible undo/restore (`biocoach.calendar.undoButton`, which clears after restore into restored states with Delete remaining visible).

## How a user reaches it
- Production: Tap the `Plan` tab or `Plan Gym & Walk` (`biocoach.root.openCalendarButton`) on the Dashboard.
- Deterministic DEBUG UAT scenarios: `--biocoach-scenario <calendarEmpty|calendarDenied|calendarRestricted|calendarEmptyCalendars|calendarPopulated|calendarJammed|calendarNoFit|calendarOffline|calendarError>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Sweep all declared scenarios with `./scripts/verify-ios-app.sh --sweep-scenarios`.
3. Drive interactive transitions:
   - From Dashboard (`empty` or `populated`), tap `biocoach.root.openCalendarButton` and verify `biocoach.calendar.title`.
   - Launch `--biocoach-scenario calendarEmpty` -> tap `biocoach.calendar.requestAccessButton` -> verify calendar picker and computed gym/walk slots appear.
   - Launch `--biocoach-scenario calendarPopulated` -> tap `biocoach.calendar.refreshButton`, toggle both `biocoach.calendar.toggleCalendarButton` (Work) and `biocoach.calendar.secondaryToggleCalendarButton` (Personal) -> verify slots recompute; tap `biocoach.calendar.scheduleButton` -> verify persisted block in `biocoach.calendar.savedPlansList`, then test `biocoach.calendar.deleteBlockButton` and `biocoach.calendar.undoButton` restore (confirming `undoButton` clears and `deleteBlockButton` remains visible in `populatedGymRestored`).
   - Launch `--biocoach-scenario calendarJammed` -> verify 15-min MVS derived by planner -> tap `biocoach.calendar.mvsFallbackButton` -> undo.
   - Launch `--biocoach-scenario calendarNoFit`, `calendarDenied`, `calendarRestricted`, and `calendarEmptyCalendars` -> verify `biocoach.calendar.refreshButton` (on denied/restricted/emptyCalendars) and manual planning (`biocoach.calendar.manualPlanButton`) save locally and undo cleanly.
   - Launch `--biocoach-scenario calendarOffline` -> interact with `biocoach.calendar.manualActivityPicker`, `biocoach.calendar.manualStartStepper`, and `biocoach.calendar.manualDurationPicker` -> save timed manual plan -> delete -> restore into `offlineRestored` (without `undoButton`).
   - Launch `--biocoach-scenario calendarError` -> verify manual planning still works and `biocoach.calendar.retryButton` recovers via `CalendarSyncCoordinator`.

## What usually lies
- Hard-coded slot cards disconnected from `CalendarSlotPlanner` or calendar selection toggles.
- Ephemeral boolean scheduling state that does not persist across relaunches or fail cleanly on overlaps.
- Calendar permission denials, restrictions, or sync errors that block offline manual planning.
- Unvalidated undo/restore actions that silently reintroduce overlapping blocks or keep stale undo buttons visible after restore.
