# Feature: Apple Watch set logger (`watch-logger`)

## What exists
- Watch-only SwiftUI logger in `Apps/SpindleWatch`: load (2.5 kg Crown steps), reps, RIR, MMC (1-5), tension (1-5), edit, delete, and finish.
- Local-first: the draft saves after every change; finished sessions wait in a durable outbox until the iPhone confirms them.
- iPhone receiver interface: `WatchSessionIngestor` (`SpindleSync`) de-duplicates by stable session ID; `WatchConnectivityReceiver` forwards WatchConnectivity payloads to it.

## How a user reaches it
- Launch `SpindleWatch` on an Apple Watch simulator. Idle shows `spindle.watch.ready`; the iPhone training slice wires the receiver.

## How to drive it
1. Build with `xcodebuild -scheme SpindleWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)'`, then `xcrun simctl launch <watch> io.github.vladyslawwww.spindle.watchkitapp`.
2. Tap `spindle.watch.startSession`, adjust `spindle.watch.load` / `reps` / `rir`, tap `spindle.watch.mmc.4`, `spindle.watch.tension.5`, then `spindle.watch.saveSet`.
3. Tap a set (`spindle.watch.set.0`) to edit and `spindle.watch.saveSet` to update; tap `spindle.watch.deleteSet.0` to remove.
4. Tap `spindle.watch.finishSession`. With no paired iPhone, `spindle.watch.syncPending` shows and the session stays saved; `spindle.watch.undoFinish` reopens it; `spindle.watch.retrySync` retries.
5. Synthetic retries and duplicate delivery are covered by `swift test --filter SpindleSyncTests`.

## What usually lies
- A queued WatchConnectivity transfer looks delivered but the iPhone never stored it. Only an `accepted` or `duplicate` receipt clears the outbox.
- Relaunch silently dropping the draft instead of resuming the same session ID.
- Finish with zero sets creating an empty session.
