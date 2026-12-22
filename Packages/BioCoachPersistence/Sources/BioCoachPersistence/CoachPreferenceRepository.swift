public import Foundation

public struct CoachPreferenceSnapshot: Codable, Equatable, Sendable {
    public let choices: [Int]
    public let confirmedMinuteOfDay: Int?
    public let correctedMinuteOfDay: Int?
    public let revision: Int
    public let previousCorrection: Int?
    public let undoRevision: Int?

    public var inferredMinuteOfDay: Int? {
        let valid = choices.filter { (0 ..< 1440).contains($0) }
        guard valid.count >= 3 else { return nil }
        let counts = Dictionary(grouping: valid, by: { $0 }).mapValues(\.count)
        guard let mode = counts.max(by: { left, right in
            left.value == right.value ? left.key > right.key : left.value < right.value
        }), mode.value >= 3 else { return nil }
        return mode.key
    }

    public var preferredMinuteOfDay: Int? {
        correctedMinuteOfDay ?? confirmedMinuteOfDay ?? inferredMinuteOfDay
    }

    public var isProvisional: Bool {
        correctedMinuteOfDay == nil && confirmedMinuteOfDay == nil && inferredMinuteOfDay != nil
    }

    public var correctionUndo: CoachPreferenceUndo? {
        guard let undoRevision, undoRevision == revision, correctedMinuteOfDay != nil else { return nil }
        return CoachPreferenceUndo(revision: undoRevision, previousCorrection: previousCorrection)
    }

    public init(
        choices: [Int] = [],
        confirmedMinuteOfDay: Int? = nil,
        correctedMinuteOfDay: Int? = nil,
        revision: Int = 0,
        previousCorrection: Int? = nil,
        undoRevision: Int? = nil
    ) {
        self.choices = choices
        self.confirmedMinuteOfDay = confirmedMinuteOfDay
        self.correctedMinuteOfDay = correctedMinuteOfDay
        self.revision = revision
        self.previousCorrection = previousCorrection
        self.undoRevision = undoRevision
    }
}

public struct CoachPreferenceUndo: Equatable, Sendable {
    public let revision: Int
    public let previousCorrection: Int?
}

public enum CoachPreferenceRepositoryError: Error, Sendable {
    case invalidSnapshot
}

public actor CoachPreferenceRepository {
    public static let local = CoachPreferenceRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/coach-preferences.json")
    )

    private let file: URL?
    private var state = CoachPreferenceSnapshot()
    private var hasLoaded = false

    public init(file: URL?) {
        self.file = file
    }

    public func fetch() throws -> CoachPreferenceSnapshot {
        try loadIfNeeded()
        return state
    }

    public func restore(_ snapshot: CoachPreferenceSnapshot) throws {
        guard
            snapshot.choices.allSatisfy({ (0 ..< 1440).contains($0) }),
            snapshot.confirmedMinuteOfDay.map({ (0 ..< 1440).contains($0) }) ?? true,
            snapshot.correctedMinuteOfDay.map({ (0 ..< 1440).contains($0) }) ?? true,
            snapshot.previousCorrection.map({ (0 ..< 1440).contains($0) }) ?? true,
            snapshot.revision >= 0,
            snapshot.undoRevision.map({ $0 <= snapshot.revision }) ?? true
        else {
            throw CoachPreferenceRepositoryError.invalidSnapshot
        }
        try loadIfNeeded()
        try persist(snapshot)
        state = snapshot
    }

    @discardableResult
    public func recordChoice(minuteOfDay: Int) throws -> CoachPreferenceSnapshot {
        try loadIfNeeded()
        guard (0 ..< 1440).contains(minuteOfDay) else { return state }
        let candidate = CoachPreferenceSnapshot(
            choices: Array((state.choices + [minuteOfDay]).suffix(30)),
            confirmedMinuteOfDay: state.confirmedMinuteOfDay,
            correctedMinuteOfDay: state.correctedMinuteOfDay,
            revision: state.revision + 1
        )
        try persist(candidate)
        state = candidate
        return state
    }

    @discardableResult
    public func confirmInference() throws -> CoachPreferenceSnapshot {
        try loadIfNeeded()
        guard let inferred = state.inferredMinuteOfDay else { return state }
        let candidate = CoachPreferenceSnapshot(
            choices: state.choices,
            confirmedMinuteOfDay: inferred,
            revision: state.revision + 1
        )
        try persist(candidate)
        state = candidate
        return state
    }

    public func correct(minuteOfDay: Int) throws -> CoachPreferenceUndo? {
        try loadIfNeeded()
        guard (0 ..< 1440).contains(minuteOfDay) else { return nil }
        let previous = state.correctedMinuteOfDay
        let candidate = CoachPreferenceSnapshot(
            choices: state.choices,
            correctedMinuteOfDay: minuteOfDay,
            revision: state.revision + 1,
            previousCorrection: previous,
            undoRevision: state.revision + 1
        )
        try persist(candidate)
        state = candidate
        return CoachPreferenceUndo(revision: state.revision, previousCorrection: previous)
    }

    @discardableResult
    public func undo(_ change: CoachPreferenceUndo) throws -> Bool {
        try loadIfNeeded()
        guard
            state.revision == change.revision,
            state.undoRevision == change.revision,
            state.correctedMinuteOfDay != nil else { return false }
        let candidate = CoachPreferenceSnapshot(
            choices: state.choices,
            correctedMinuteOfDay: change.previousCorrection,
            revision: state.revision + 1
        )
        try persist(candidate)
        state = candidate
        return true
    }

    private func loadIfNeeded() throws {
        guard !hasLoaded else { return }
        if let file, FileManager.default.fileExists(atPath: file.path) {
            let data = try Data(contentsOf: file)
            state = try JSONDecoder().decode(CoachPreferenceSnapshot.self, from: data)
        }
        hasLoaded = true
    }

    private func persist(_ candidate: CoachPreferenceSnapshot) throws {
        guard let file else { return }
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(candidate).write(to: file, options: .atomic)
    }
}
