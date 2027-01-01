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

    private struct Day {
        let days: [TodayGlance]
        let exercises: [RecentExercise]
        let restSeconds: Int
    }

    private var inbox: WatchInbox?
    private var receiver: WatchConnectivityReceiver?
    private var day: Day?
    private var sent: WatchHandoff?

    private init() {}

    /// - Parameter onWorkout: Called after a workout from the Watch is saved.
    func connect(
        perform: @escaping @MainActor (SurfaceAction, Date) async throws -> Void,
        onWorkout: @escaping @MainActor () async -> Void
    ) {
        let sink = WatchWorkoutSink(repository: TrainingSessionStore.localRepository, onSaved: onWorkout)
        let inbox = WatchInbox(
            file: .applicationSupportDirectory.appending(path: "Spindle/watch-inbox.json"),
            receiver: WatchSessionIngestor(sink: sink),
            perform: { action in
                let task = await UIApplication.shared.beginBackgroundTask()
                defer { Task { await UIApplication.shared.endBackgroundTask(task) } }
                try await perform(action.action, action.date)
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

    func update(days: [TodayGlance], workouts: [WorkoutSession]) async {
        var restSeconds = TrainingStylePreferences.standard.defaultRestSeconds
        do {
            restSeconds = try await FileTrainingStyleRepository.local.load()?
                .defaultRestSeconds ?? restSeconds
        } catch {
            // The usual rest is good enough until the file can be read.
        }
        day = Day(
            days: days,
            exercises: workouts.recentExercises(limit: Self.exerciseLimit),
            restSeconds: restSeconds
        )
        await send()
    }

    private func send() async {
        guard let day, let inbox, let receiver else { return }
        let confirmed: [UUID]
        do {
            confirmed = try await inbox.confirmed()
        } catch { return }
        let next = WatchHandoff(
            days: day.days,
            recentExercises: day.exercises,
            restSeconds: day.restSeconds,
            confirmed: confirmed,
            sentAt: .now
        )
        if receiver.send(next, wakingWatchFace: next.days != sent?.days) {
            sent = next
        }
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
