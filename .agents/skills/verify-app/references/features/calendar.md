# Activity planner

Coach plans gym and walk blocks. There is no separate calendar screen.

1. In Coach, ask for a session at a time and check the approval card: it shows the day, the time and the calendar.
2. Approve it, see the plan in the reply, then undo.
3. For busy windows, run the `CalendarSlotFinder` tests with synthetic intervals.

Calendar tests use only `InMemoryCalendarDataSource`: move an owned event, add overlapping meetings on repeated
refreshes, and check that the link stays single and unchanged. No live calendar account is needed.
