# Feature: Calendar Planning (`calendar`)

## What exists
- Calendar planning title (`biocoach.calendar.title`).
- Contextual calm status banner (`biocoach.calendar.statusBanner`) for calendar connection prompts, jammed day notices, offline mode, or sync errors.
- Recommended activity slot card (`biocoach.calendar.slotCard`) showing workout windows with buffer minutes.
- Explicit permissions prompt button (`biocoach.calendar.requestAccessButton`).
- Schedule action button (`biocoach.calendar.scheduleButton`) for primary gym and walk recommendations.
- Low-friction 15-minute Minimum Viable Session button (`biocoach.calendar.mvsFallbackButton`) for jammed calendars.
- Manual offline planning button (`biocoach.calendar.manualPlanButton`).
- Sync retry recovery button (`biocoach.calendar.retryButton`).
- Reversible plan cancellation button (`biocoach.calendar.undoButton`).

## How a user reaches it
- Deterministic UAT launch via `--biocoach-scenario <calendarEmpty|calendarPopulated|calendarJammed|calendarOffline|calendarError>`.

## How to drive it
1. Run `./scripts/verify-ios-app.sh doctor` to confirm Simulator readiness.
2. Sweep all declared scenarios with `./scripts/verify-ios-app.sh --sweep-scenarios`.
3. Drive interactive transitions:
   - Launch `--biocoach-scenario calendarEmpty` -> tap `biocoach.calendar.requestAccessButton` -> verify transition to populated slot recommendation.
   - Launch `--biocoach-scenario calendarPopulated` -> tap `biocoach.calendar.scheduleButton` -> verify block scheduled and `biocoach.calendar.undoButton` appears.
   - Tap `biocoach.calendar.undoButton` -> verify block plan cancelled and `biocoach.calendar.scheduleButton` returns.
   - Launch `--biocoach-scenario calendarJammed` -> tap `biocoach.calendar.mvsFallbackButton` -> verify 15-minute MVS scheduled.
   - Launch `--biocoach-scenario calendarOffline` -> tap `biocoach.calendar.manualPlanButton` -> verify manual plan scheduled.
   - Launch `--biocoach-scenario calendarError` -> tap `biocoach.calendar.retryButton` -> verify sync recovers to populated state.

## What usually lies
- Scheduling actions that fail to provide a reversible undo state.
- Calendar sync errors that block local offline manual planning.
- Jammed days that show guilt-inducing text instead of offering a calm 15-minute session.
