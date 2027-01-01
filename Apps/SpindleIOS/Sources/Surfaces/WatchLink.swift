import Foundation
import SpindleDomain
import SpindlePersistence
import SpindleSync
import UIKit

/// Keeps the Watch in step: sends it the day and takes in its taps and workouts.
@MainActor
final class WatchLink {
    static let shared = WatchLink()
    private static let exerciseLimit = 20
    /// More than anyone logs in a day. Older ones are in `savedTaps`.
    private static let waterLogLimit = 50

    private struct Day {
        let days: [TodayGlance]
        let exercises: [RecentExercise]
        let restSeconds: Int
        let savedTaps: [UUID]
        let waterLogs: [UUID]
    }

    private var inbox: WatchInbox?
    private var receiver: WatchConnectivityReceiver?
    private var day: Day?
    private var sent: WatchHandoff?

    private init() {}

    /// - Parameters:
    ///   - save: Saves one tap. The same tap again must change nothing.
    ///   - onChange: Called after taps or a workout from the Watch are saved.
    func connect(
        save: @escaping @MainActor (WatchAction) async throws -> Void,
        onChange: @escaping @MainActor () async -> Void
    ) {
        let sink = WatchWorkoutSink(repository: TrainingSessionStore.localRepository, onSaved: onChange)
        let inbox = WatchInbox(
            file: .applicationSupportDirectory.appending(path: "Spindle/watch-inbox.json"),
            receiver: WatchSessionIngestor(sink: sink),
            perform: { tap in
                let time = await BackgroundTime()
                defer { Task { await time.end() } }
                try await save(tap)
            },
            onPerformed: {
                let time = await BackgroundTime()
                await onChange()
                await time.end()
            }
        )
        let receiver = WatchConnectivityReceiver(inbox: inbox) {
            Task { await Self.shared.send() }
        }
        self.inbox = inbox
        self.receiver = receiver
        receiver.activate()
        retry()
    }

    /// Call after unlocking, when records can be saved again.
    func retry() {
        Task { await receiver?.retry() }
    }

    /// The Watch taps that are saved. Read this before the records handed to `update`.
    func savedTaps() async -> [UUID]? {
        do {
            return try await inbox?.confirmed()
        } catch {
            // Before the first unlock nothing can be read. The Watch keeps its taps until then.
            return nil
        }
    }

    /// - Parameters:
    ///   - waterLogs: The bottles `days` counts. One from the Watch has the ID of its tap, so the Watch
    ///     never adds it a second time, even when it was saved after `savedTaps` was read.
    ///   - savedTaps: The Watch taps saved before the records were read.
    func update(
        days: [TodayGlance],
        workouts: [WorkoutSession],
        waterLogs: [WaterIntakeLog],
        savedTaps: [UUID]
    ) async {
        var restSeconds = TrainingStylePreferences.standard.defaultRestSeconds
        do {
            restSeconds = try await FileTrainingStyleRepository.local.load()?
                .defaultRestSeconds ?? restSeconds
        } catch {
            // The usual rest is good enough until the file can be read.
        }
        // Another reader was faster and has newer taps.
        guard savedTaps.follows(day?.savedTaps ?? []) else { return }
        day = Day(
            days: days,
            exercises: workouts.recentExercises(limit: Self.exerciseLimit),
            restSeconds: restSeconds,
            savedTaps: savedTaps,
            waterLogs: waterLogs.suffix(Self.waterLogLimit).map(\.id)
        )
        send()
    }

    private func send() {
        guard let day, let receiver else { return }
        let next = WatchHandoff(
            days: day.days,
            recentExercises: day.exercises,
            restSeconds: day.restSeconds,
            confirmed: day.savedTaps + day.waterLogs,
            sentAt: .now
        )
        if receiver.send(next, wakingWatchFace: next.days != sent?.days) {
            sent = next
        }
    }
}

/// Time to finish while the app is in the background. iOS ends the app if it is never given back.
@MainActor
private final class BackgroundTime {
    private var task = UIBackgroundTaskIdentifier.invalid

    init() {
        task = UIApplication.shared.beginBackgroundTask { [weak self] in self?.end() }
    }

    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

private struct WatchWorkoutSink: WatchSessionSinkProtocol {
    let repository: any WorkoutSessionRepositoryProtocol
    let onSaved: @MainActor () async -> Void

    func containsSession(id: UUID) async throws -> Bool {
        try await repository.fetch(id: id) != nil
    }

    func saveSession(_ session: WorkoutSession) async throws {
        try await repository.upsert(session)
        await onSaved()
    }
}
