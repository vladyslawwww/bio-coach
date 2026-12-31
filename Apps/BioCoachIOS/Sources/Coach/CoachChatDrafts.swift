import BioCoachDomain
import Foundation

/// Unsent text and photos per chat. Held outside the chat screen so leaving it loses nothing.
@Observable
@MainActor
final class CoachChatDrafts {
    var text: [UUID?: String] = [:]
    var photos: [UUID?: [CoachChatAttachment]] = [:]
}
