# Activity planner

Launch the `calendarPlan` scenario or open Plan an Activity from the dashboard.
On a simulator, find and save a slot without connecting calendars. Delete the
plan, verify it disappears, and tap Undo last change to restore it. For busy-window
cases, run the CalendarSlotFinder tests with synthetic intervals.

Calendar reconciliation regressions use only `InMemoryCalendarDataSource`: move an owned event,
introduce overlapping synthetic meetings on repeated refresh, and verify the event link remains
single and unchanged. No live calendar account is needed.

## Continuous release proof

From `--biocoach-scenario releaseProof` in DEBUG, continue through the completed intake and open
Plan. Tap Connect calendars to load the seeded synthetic work calendar, then use "Find an
alternative in this window" on the overlapping gym block. The other gym block is already missed;
choose its 15-minute MVS recovery, then undo the latest plan change and confirm the original block
returns. The calendar source, plan repository, and recovery clock are in memory.
