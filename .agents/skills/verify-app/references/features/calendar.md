# Activity planner

Launch the `calendarPlan` scenario or open Plan an Activity from the dashboard.
On a simulator, find and save a slot without connecting calendars. Delete the
plan, verify it disappears, and tap Undo last change to restore it. For busy-window
cases, run the CalendarSlotFinder tests with synthetic intervals.

Calendar reconciliation regressions use only `InMemoryCalendarDataSource`: move an owned event,
introduce overlapping synthetic meetings on repeated refresh, and verify the event link remains
single and unchanged. No live calendar account is needed.
