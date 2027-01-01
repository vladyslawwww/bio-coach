public import Foundation
public import SpindleDomain

/// One tap on the Watch. The ID makes sure it counts once, however often it is delivered.
public struct WatchAction: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let action: SurfaceAction
    /// When it was tapped, which may be long before the iPhone hears about it.
    public let date: Date

    public init(id: UUID = UUID(), action: SurfaceAction, date: Date) {
        self.id = id
        self.action = action
        self.date = date
    }
}

/// What the iPhone tells the Watch.
public struct WatchHandoff: Codable, Equatable, Sendable {
    public let days: [TodayGlance]
    public let recentExercises: [RecentExercise]
    public let restSeconds: Int
    /// Taps already counted in `days`.
    public let confirmed: [UUID]
    public let sentAt: Date

    public init(
        days: [TodayGlance],
        recentExercises: [RecentExercise],
        restSeconds: Int,
        confirmed: [UUID],
        sentAt: Date
    ) {
        self.days = days
        self.recentExercises = recentExercises
        self.restSeconds = restSeconds
        self.confirmed = confirmed
        self.sentAt = sentAt
    }
}

public extension [UUID] {
    /// Whether these confirmed taps are at least as new as `earlier`.
    func follows(_ earlier: [UUID]) -> Bool {
        earlier.last.map(contains) ?? true
    }
}

/// The day on the Watch: what the iPhone last said, plus taps it has not counted yet.
public struct WatchDay: Codable, Equatable, Sendable {
    public private(set) var handoff: WatchHandoff?
    public private(set) var waiting: [WatchAction] = []

    public init() {}

    public var days: [TodayGlance] {
        (handoff?.days ?? []).map { day in
            waiting.filter { day.dayID == $0.dayID }.reduce(day) { $0.applying($1.action) }
        }
    }

    /// An older message that arrives late changes nothing.
    public mutating func receive(_ next: WatchHandoff) {
        guard next.sentAt >= handoff?.sentAt ?? .distantPast else { return }
        handoff = next
        waiting.removeAll { next.confirmed.contains($0.id) }
    }

    public mutating func add(_ action: WatchAction) {
        waiting.append(action)
    }
}

private extension WatchAction {
    /// The Watch and iPhone share a time zone, so the tap's own day is the one to change.
    var dayID: String {
        switch action {
        case let .finishStep(_, dayID): dayID
        case .logBottle: DailyHealthSnapshot.dayIdentifier(for: date, calendar: .current)
        }
    }
}
