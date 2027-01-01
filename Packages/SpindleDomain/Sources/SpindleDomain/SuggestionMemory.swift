public import Foundation

/// What was tried and refused, so nothing is asked twice and everything can be taken back.
public struct SuggestionMemory: Codable, Equatable, Sendable {
    static let day = 86400.0
    /// After a no or an undo.
    public static let refusedDays = 90.0
    /// After trying something, or changing it by hand. The logs need this long to show the new way.
    public static let settlingDays = 28.0

    private struct Quiet: Codable, Equatable {
        var until: Date
        /// Only waiting for the logs to catch up, and not a no.
        var isTrial: Bool
    }

    /// What is in use because of a suggestion, oldest first.
    public private(set) var inUse: [Suggestion] = []
    private var lastSeen: [SuggestedSetting] = []
    private var quiet: [String: Quiet] = [:]
    private var answeredAt: Date?

    public init() {}

    /// Learns what was changed by hand since the last look. Those settings belong to the person again.
    public mutating func look(at settings: AdjustableSettings, now: Date) {
        let current = settings.all
        defer { lastSeen = current }
        guard !lastSeen.isEmpty else { return }
        let old = Dictionary(lastSeen.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let new = Dictionary(current.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        for key in Set(old.keys).union(new.keys) where old[key] != new[key] {
            if let subject = (new[key] ?? old[key])?.subject {
                keepQuiet(subject, days: Self.settlingDays, now: now)
            }
            inUse.removeAll { $0.id == key }
        }
    }

    public mutating func tried(_ suggestion: Suggestion, leaving settings: AdjustableSettings, now: Date) {
        // A second change to one setting still goes back to where it was before the first, unless it just
        // did.
        let first = inUse.first { $0.id == suggestion.id && $0.from != suggestion.to }
        inUse.removeAll { $0.id == suggestion.id }
        inUse.append(Suggestion(
            from: first?.from ?? suggestion.from,
            to: suggestion.to,
            title: suggestion.title,
            reason: suggestion.reason,
            pillar: suggestion.pillar,
            isNeeded: suggestion.isNeeded
        ))
        quiet[suggestion.to.subject] = Quiet(
            until: now.addingTimeInterval(Self.settlingDays * Self.day), isTrial: true
        )
        answeredAt = now
        lastSeen = settings.all
    }

    public mutating func refused(_ suggestion: Suggestion, now: Date) {
        keepQuiet(suggestion.to.subject, days: Self.refusedDays, now: now)
        answeredAt = now
    }

    public mutating func undid(
        _ suggestions: [Suggestion], leaving settings: AdjustableSettings, now: Date
    ) {
        for suggestion in suggestions {
            inUse.removeAll { $0 == suggestion }
            keepQuiet(suggestion.to.subject, days: Self.refusedDays, now: now)
        }
        answeredAt = now
        lastSeen = settings.all
    }

    /// A new goal can need what an earlier trial changed, so that wait does not hold it back. A no does.
    public func open(_ suggestions: [Suggestion], now: Date) -> [Suggestion] {
        suggestions.filter { suggestion in
            guard let quiet = quiet[suggestion.to.subject] else { return true }
            return quiet.until <= now || suggestion.isNeeded && quiet.isTrial
        }
    }

    /// The day brings up one thing, and nothing more once it was answered.
    public func offer(from open: [Suggestion], now: Date, calendar: Calendar) -> Suggestion? {
        if let answeredAt, calendar.isDate(answeredAt, inSameDayAs: now) {
            return nil
        }
        return open.first
    }

    /// The settings without these suggestions. One that no longer holds is left alone.
    public static func undoing(
        _ suggestions: [Suggestion], in settings: AdjustableSettings
    ) throws -> AdjustableSettings {
        try suggestions.reduce(settings) { current, suggestion in
            current.holds(suggestion.to) ? try suggestion.from.applied(to: current) : current
        }
    }

    private mutating func keepQuiet(_ subject: String, days: Double, now: Date) {
        let until = now.addingTimeInterval(days * Self.day)
        quiet[subject] = Quiet(until: max(until, quiet[subject]?.until ?? until), isTrial: false)
    }
}
