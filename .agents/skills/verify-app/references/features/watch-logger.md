# Feature: Apple Watch set logger (`watch-logger`)

## What exists
- Watch-only SwiftUI logger in `Apps/BioCoachWatch`: load (2.5 kg Crown steps), reps, RIR, MMC (1-5), tension (1-5), edit, delete, and finish.
- Local-first: the draft saves after every change; finished sessions wait in a durable outbox until the iPhone confirms them.
- iPhone receiver interface: `WatchSessionIngestor` (`BioCoachSync`) de-duplicates by stable session ID; `WatchConnectivityReceiver` forwards WatchConnectivity payloads to it.

## How a user reaches it
- Launch `BioCoachWatch` on an Apple Watch simulator. Idle shows `biocoach.watch.ready`; the iPhone training slice wires the receiver.

## How to drive it
1. Build with `xcodebuild -scheme BioCoachWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)'`, then `xcrun simctl launch <watch> dev.biocoach.ios.watchkitapp`.
2. Tap `biocoach.watch.startSession`, adjust `biocoach.watch.load` / `reps` / `rir`, tap `biocoach.watch.mmc.4`, `biocoach.watch.tension.5`, then `biocoach.watch.saveSet`.
3. Tap a set (`biocoach.watch.set.0`) to edit and `biocoach.watch.saveSet` to update; tap `biocoach.watch.deleteSet.0` to remove.
4. Tap `biocoach.watch.finishSession`. With no paired iPhone, `biocoach.watch.syncPending` shows and the session stays saved; `biocoach.watch.undoFinish` reopens it; `biocoach.watch.retrySync` retries.
5. Synthetic retries and duplicate delivery are covered by `swift test --filter BioCoachSyncTests`.

## What usually lies
- A queued WatchConnectivity transfer looks delivered but the iPhone never stored it. Only an `accepted` or `duplicate` receipt clears the outbox.
- Relaunch silently dropping the draft instead of resuming the same session ID.
- Finish with zero sets creating an empty session.
