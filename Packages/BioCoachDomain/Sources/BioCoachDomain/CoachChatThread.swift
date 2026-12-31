public import Foundation

/// A persisted multi-turn conversation thread with the BYOK AI harness.
public struct CoachChatThread: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let messages: [CoachChatMessage]
    public let createdAt: Date
    public let updatedAt: Date
    public let pendingTurn: Data?

    public init(
        id: UUID = UUID(),
        title: String = "New Chat",
        messages: [CoachChatMessage] = [],
        createdAt: Date,
        updatedAt: Date? = nil,
        pendingTurn: Data? = nil
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.title = trimmed.isEmpty ? "New Chat" : trimmed
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.pendingTurn = pendingTurn
    }

    public func appending(_ message: CoachChatMessage) -> Self {
        let nextTitle: String = if title == "New Chat", message.role == .user {
            String(message.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(42))
        } else {
            title
        }
        return Self(
            id: id,
            title: nextTitle.isEmpty ? title : nextTitle,
            messages: messages + [message],
            createdAt: createdAt,
            updatedAt: message.createdAt,
            pendingTurn: pendingTurn
        )
    }

    public func savingPendingTurn(_ checkpoint: Data?) -> Self {
        Self(
            id: id,
            title: title,
            messages: messages,
            createdAt: createdAt,
            updatedAt: updatedAt,
            pendingTurn: checkpoint
        )
    }

    public func markingToolActionUndone(messageID: UUID, actionID: UUID) -> Self {
        Self(
            id: id,
            title: title,
            messages: messages.map { $0.id == messageID ? $0.markingToolActionUndone(id: actionID) : $0 },
            createdAt: createdAt,
            updatedAt: updatedAt,
            pendingTurn: pendingTurn
        )
    }
}

/// Persistent long-term memory fact remembered by the AI harness across conversations.
public struct CoachMemoryNote: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let category: String
    public let content: String
    public let updatedAt: Date

    public init(
        id: UUID = UUID(),
        category: String = "general",
        content: String,
        updatedAt: Date
    ) {
        let cleanCategory = category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.category = cleanCategory.isEmpty ? "general" : cleanCategory
        self.content = cleanContent
        self.updatedAt = updatedAt
    }
}
