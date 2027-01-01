# Feature: Apple Watch (`watch-logger`)

## What exists
- Four pages in `Apps/SpindleWatch`: next step, goals, water, training. Training opens the set logger with a rest timer.
- Watch face widgets in `Apps/SpindleWatch/Widgets`: next step, goals, water.
- iPhone to Watch: `WatchLink` sends a `WatchHandoff` whenever the day changes.
- Watch to iPhone: taps are `WatchAction`s, finished sessions are envelopes in a durable outbox. `WatchInbox` takes both, counts each once, and keeps them while the iPhone is locked.

## How to drive it
1. Use a connected pair (`xcrun simctl list pairs`). Build `SpindleIOS` with simulator signing so app groups work, then install `SpindleIOS.app` on the iPhone and `SpindleIOS.app/Watch/SpindleWatch.app` on the Watch.
2. Open the iPhone app first. The Watch then shows `spindle.watch.headline` with the same step as the iPhone.
3. Tap `spindle.watch.finishStep` or `spindle.watch.logBottle`. The iPhone and its widgets follow.
4. On the training page tap `spindle.watch.startSession`, adjust `spindle.watch.load` / `reps` / `rir`, tap `spindle.watch.saveSet`. The rest timer starts: `spindle.watch.restMore`, `spindle.watch.restSkip`.
5. Tap `spindle.watch.finishSession`. Without an iPhone `spindle.watch.syncPending` shows, and the workout goes out when it is back.
6. Delivery rules are covered by `swift test --filter SpindleSyncTests`.

## What usually lies
- The simulator only delivers live messages. Background transfers need real devices.
- A queued transfer looks delivered but the iPhone never stored it. Only an `accepted` or `duplicate` receipt clears the outbox.
- Relaunch silently dropping the draft instead of resuming the same session ID.
- An unsigned build has no app group, so watch faces show sample data.
