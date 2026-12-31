# Training

Launch with `--biocoach-scenario empty|populated|offline|error` to open Training directly. From the day, use **Start training** or **Everything**.

1. On an empty day, start from **Add exercise** (`biocoach.train.addExerciseButton`) and from a routine (`biocoach.train.routinesButton`).
2. Open an exercise. The last weight and reps are filled in. Change one, log the set, and check the count in words ("1 of 3 sets done") beside the threads.
3. Edit a set, delete it, then undo.
4. Check that the rest timer starts, stays visible on the training list and shows on the Lock Screen.
5. In **Workout routines**, choose how long you have. A shorter time names the exercises it keeps.
6. Move to the previous and next day, pick a date, and check that sets stay on their own day.
7. Go back to the day. The Strength row counts the new sets.
8. In `error` and `offline`, read the message, log a set, relaunch and check that it is still there.

## What usually lies

- Logged sets lost when saving fails.
- A heavier target after an easy-looking set that was followed by soreness or low energy.
- A changed target that hides why the first one was suggested.
- Blame or a reset count when a short session is the only work logged.
