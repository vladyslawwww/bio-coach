public import Foundation

/// Role of a message in a persistent BYOK AI harness conversation.
public enum ClewChatRole: String, Codable, Equatable, Sendable {
    case user
    case assistant
}

/// Summary of one tool call executed by the AI harness during an assistant turn.
public struct ClewToolActionRecord: Identifiable, Codable, Equatable, Sendable {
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

/// Image attachment sent alongside a user chat message for multimodal vision analysis.
public struct ClewChatAttachment: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let mimeType: String
    public let base64Data: String
    public let caption: String?

    public init(
        id: UUID = UUID(),
        mimeType: String = "image/jpeg",
        base64Data: String,
        caption: String? = nil
    ) {
        self.id = id
        self.mimeType = mimeType
        self.base64Data = base64Data
        let trimmed = caption?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.caption = trimmed?.isEmpty == true ? nil : trimmed
    }
}

/// One persisted turn in a Spindle AI harness conversation.
public struct ClewChatMessage: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let role: ClewChatRole
    public let text: String
    public let toolActions: [ClewToolActionRecord]
    public let attachments: [ClewChatAttachment]
    public let createdAt: Date
    public let modelTranscript: Data?
    public let question: ClewQuestion?
    public let reasoningSummary: String?

    public init(
        id: UUID = UUID(),
        role: ClewChatRole,
        text: String,
        toolActions: [ClewToolActionRecord] = [],
        attachments: [ClewChatAttachment] = [],
        createdAt: Date,
        modelTranscript: Data? = nil,
        question: ClewQuestion? = nil,
        reasoningSummary: String? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.toolActions = toolActions
        self.attachments = attachments
        self.createdAt = createdAt
        self.modelTranscript = modelTranscript
        self.question = question
        self.reasoningSummary = reasoningSummary
    }

    public func markingToolActionUndone(id actionID: UUID) -> Self {
        Self(
            id: id,
            role: role,
            text: text,
            toolActions: toolActions.map { $0.id == actionID ? $0.markedUndone() : $0 },
            attachments: attachments,
            createdAt: createdAt,
            modelTranscript: modelTranscript,
            question: question,
            reasoningSummary: reasoningSummary
        )
    }
}
