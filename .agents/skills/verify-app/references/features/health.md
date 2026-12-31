# Numbers, logs and Apple Health

Launch with `--biocoach-scenario healthEmpty|healthPopulated|healthOffline|healthError`. The app opens on Numbers.

1. Open **Numbers**. Each reading (`biocoach.numbers.reading`) has a name, a value with its unit and a source. Tap one and check that it opens what it is made of. Missing data says so and is never zero.
2. In `healthError`, check the message and **Try again** (`biocoach.banner.retry`) on the day and in Numbers. The message goes away after a refresh that works.
3. In `healthOffline`, check that food, water and check-ins still save.
4. From **Everything**, open **Food**, **Water**, **Coffee**, **Supplements**, **Body**, **Check-in** and **Alcohol or medication**. Log one thing in each, see it in the list, then undo or delete it.
5. Open **Settings**. Connect Apple Health, then turn it off. Imported readings go away and manual ones stay.
6. In **Settings**, import a Fitatu CSV, check the preview, import it, then undo.

## What usually lies

- Querying HealthKit before the user allowed it.
- Heart readings or the Fitatu source lost when duplicates are merged.
- A failed load shown as "no data".
