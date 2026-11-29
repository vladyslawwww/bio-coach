public import Foundation

public enum IntakeQuestion: String, CaseIterable, Codable, Sendable, Identifiable {
    case goals
    case schedule
    case equipment
    case constraints
    case currentTraining
    case eatingHabits
    case sleep
    case supplements
    case recurringObstacles

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .goals: "Goals"
        case .schedule: "Schedule"
        case .equipment: "Equipment"
        case .constraints: "Constraints"
        case .currentTraining: "Current training"
        case .eatingHabits: "Eating habits"
        case .sleep: "Sleep"
        case .supplements: "Supplements"
        case .recurringObstacles: "Recurring obstacles"
        }
    }

    public var prompt: String {
        switch self {
        case .goals: "What would you like to focus on?"
        case .schedule: "When could training fit into your week?"
        case .equipment: "What equipment can you use?"
        case .constraints: "What should your plan work around?"
        case .currentTraining: "What does your training look like now?"
        case .eatingHabits: "What would be useful for your coach to know about eating?"
        case .sleep: "How has sleep been for you lately?"
        case .supplements: "Do you currently use any supplements?"
        case .recurringObstacles: "What tends to get in the way of your routine?"
        }
    }
}

public struct IntakeDraft: Codable, Equatable, Sendable {
    public let profileID: String
    public private(set) var answers: [IntakeQuestion: String]

    public var nextUnansweredQuestion: IntakeQuestion? {
        IntakeQuestion.allCases.first { question in
            guard let answer = answers[question] else { return true }
            return answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public var isComplete: Bool {
        nextUnansweredQuestion == nil
    }

    public func answer(for question: IntakeQuestion) -> String? {
        answers[question]
    }

    fileprivate init(profileID: String, answers: [IntakeQuestion: String] = [:]) {
        self.profileID = profileID
        self.answers = answers
    }

    fileprivate mutating func setAnswer(_ answer: String, for question: IntakeQuestion) {
        answers[question] = answer
    }
}

/// Stores resumable intake answers locally, isolated by a caller-provided profile identifier.
public actor IntakeDraftStore {
    private struct Archive: Codable {
        var drafts: [String: IntakeDraft]
    }

    private let file: URL?
    private var memory: [String: IntakeDraft] = [:]

    public init(file: URL?) {
        self.file = file
    }

    public static var local: IntakeDraftStore {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "BioCoach")
        return IntakeDraftStore(file: directory.appending(path: "intake-drafts.json"))
    }

    public func load(profileID: String) throws -> IntakeDraft {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        return try readDrafts()[profileID] ?? IntakeDraft(profileID: profileID)
    }

    public func save(_ answer: String, for question: IntakeQuestion, profileID: String) throws {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        var drafts = try readDrafts()
        var draft = drafts[profileID] ?? IntakeDraft(profileID: profileID)
        draft.setAnswer(answer, for: question)
        drafts[profileID] = draft
        try writeDrafts(drafts)
    }

    public func delete(profileID: String) throws {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        var drafts = try readDrafts()
        drafts.removeValue(forKey: profileID)
        try writeDrafts(drafts)
    }

    private func readDrafts() throws -> [String: IntakeDraft] {
        guard let file else { return memory }
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        let data = try Data(contentsOf: file)
        return try JSONDecoder().decode(Archive.self, from: data).drafts
    }

    private func writeDrafts(_ drafts: [String: IntakeDraft]) throws {
        guard let file else {
            memory = drafts
            return
        }
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(Archive(drafts: drafts))
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

public enum IntakeDraftStoreError: Error, Sendable {
    case emptyProfileIdentifier
}
