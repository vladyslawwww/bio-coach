public import Foundation

/// Role of a message in a persistent BYOK AI harness conversation.
public enum CoachChatRole: String, Codable, Equatable, Sendable {
    case user
    case assistant
}

/// Summary of one tool call executed by the AI harness during an assistant turn.
public struct CoachToolActionRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let toolName: String
    public let title: String
    public let detail: String
    public let isMutation: Bool
    public let undoPayload: String?
    public let isUndone: Bool

    public init(
        id: UUID = UUID(),
        toolName: String,
        title: String,
        detail: String,
        isMutation: Bool = false,
        undoPayload: String? = nil,
        isUndone: Bool = false
    ) {
        self.id = id
        self.toolName = toolName
        self.title = title
        self.detail = detail
        self.isMutation = isMutation
        self.undoPayload = undoPayload
        self.isUndone = isUndone
    }

    public func markedUndone() -> Self {
        Self(
            id: id,
            toolName: toolName,
            title: title,
            detail: detail,
            isMutation: isMutation,
            undoPayload: nil,
            isUndone: true
        )
    }
}

/// One persisted turn in a Bio-Coach AI harness conversation.
public struct CoachChatMessage: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let role: CoachChatRole
    public let text: String
    public let toolActions: [CoachToolActionRecord]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        role: CoachChatRole,
        text: String,
        toolActions: [CoachToolActionRecord] = [],
        createdAt: Date
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.toolActions = toolActions
        self.createdAt = createdAt
    }

    public func markingToolActionUndone(id actionID: UUID) -> Self {
        Self(
            id: id,
            role: role,
            text: text,
            toolActions: toolActions.map { $0.id == actionID ? $0.markedUndone() : $0 },
            createdAt: createdAt
        )
    }
}

/// A persisted multi-turn conversation thread with the BYOK AI harness.
public struct CoachChatThread: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let messages: [CoachChatMessage]
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String = "New Chat",
        messages: [CoachChatMessage] = [],
        createdAt: Date,
        updatedAt: Date? = nil
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.title = trimmed.isEmpty ? "New Chat" : trimmed
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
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
            updatedAt: message.createdAt
        )
    }

    public func markingToolActionUndone(messageID: UUID, actionID: UUID) -> Self {
        Self(
            id: id,
            title: title,
            messages: messages.map { $0.id == messageID ? $0.markingToolActionUndone(id: actionID) : $0 },
            createdAt: createdAt,
            updatedAt: updatedAt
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
