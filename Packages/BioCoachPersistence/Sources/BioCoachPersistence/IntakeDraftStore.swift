public import Foundation

public struct IntakeDraft: Codable, Equatable, Sendable {
    public let profileID: String
    fileprivate var continued: Bool?
    public private(set) var answers: [IntakeQuestion: String]

    public var nextUnansweredQuestion: IntakeQuestion? {
        IntakeQuestion.allCases.first { question in
            guard !question.isOptionalProfileQuestion else { return false }
            guard let answer = answers[question] else { return true }
            return answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public var hasContinued: Bool {
        continued == true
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

    private static let archiveLock = NSLock()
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
        return try Self.archiveLock.withLock {
            try readDrafts()[profileID] ?? IntakeDraft(profileID: profileID)
        }
    }

    public func save(_ answer: String, for question: IntakeQuestion, profileID: String) throws {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        try updateDrafts { drafts in
            var draft = drafts[profileID] ?? IntakeDraft(profileID: profileID)
            draft.setAnswer(answer, for: question)
            drafts[profileID] = draft
        }
    }

    public func complete(profileID: String) throws {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        try updateDrafts { drafts in
            guard var draft = drafts[profileID], draft.isComplete else {
                throw IntakeDraftStoreError.incompleteAnswers
            }
            draft.continued = true
            drafts[profileID] = draft
        }
    }

    /// Replaces one profile draft in a single atomic archive write for portable restore.
    public func replace(_ draft: IntakeDraft) throws {
        guard !draft.profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        try updateDrafts { drafts in
            drafts[draft.profileID] = draft
        }
    }

    public func delete(profileID: String) throws {
        guard !profileID.isEmpty else { throw IntakeDraftStoreError.emptyProfileIdentifier }
        try updateDrafts { drafts in
            drafts.removeValue(forKey: profileID)
        }
    }

    private func updateDrafts(_ update: (inout [String: IntakeDraft]) throws -> Void) throws {
        try Self.archiveLock.withLock {
            var drafts = try readDrafts()
            try update(&drafts)
            try writeDrafts(drafts)
        }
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
    case incompleteAnswers
    case emptyProfileIdentifier
}
