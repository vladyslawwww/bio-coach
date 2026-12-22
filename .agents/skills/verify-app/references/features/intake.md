# Resumable intake

## Purpose

Collect the first coach profile through short questions and retain partial answers locally so an interruption does not restart the interview.

## Questions

1. Goals
2. Schedule
3. Equipment
4. Constraints
5. Current training
6. Eating habits
7. Sleep
8. Supplements
9. Recurring obstacles

## State proof

- Launch `--biocoach-scenario intakeSourcesMissing` to verify source setup appears before intake and manual continuation remains available.
- Launch `--biocoach-scenario intakeSourcesDenied` to verify denial keeps manual continuation and Settings recovery available.
- In a normal first launch, connect Apple Health and Fitatu or choose Continue manually. Manual intake identifies insights that remain unavailable until sources are connected.
- Launch `--biocoach-scenario intake` for a fresh synthetic draft.
- Launch `--biocoach-scenario intakePopulated` to verify an earlier synthetic answer and the next unanswered question.
- Launch `--biocoach-scenario intakeOffline` to verify local capture remains available offline.
- Launch `--biocoach-scenario intakeError` to verify draft-load retry recovery.
- Launch `--biocoach-scenario intakeComplete` to review answers, edit one, or continue to Today.
- Launch `--biocoach-scenario releaseProof` in DEBUG to review the synthetic complete intake. Continue into the shared in-memory week; the same health and plan stores remain active through the other tabs.
- In a normal launch, save a partial answer, terminate and relaunch the app, and confirm it resumes at the next unanswered question. Do not authorize HealthKit or use personal profile data for this flow.
