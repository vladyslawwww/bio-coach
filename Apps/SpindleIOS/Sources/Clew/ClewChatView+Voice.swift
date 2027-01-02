import SwiftUI

extension ClewChatView {
    var voiceButton: some View {
        VoiceButton(voice: voice, purpose: "Dictate message") {
            let threadID = store.activeThread?.id
            composing = false
            voice.toggle(vocabulary: executor.trainingStore.voiceVocabulary) { text in
                // The first chat gets its ID only once it is created, possibly while recording.
                let threadID = threadID ?? store.activeThread?.id
                let current = drafts.text[threadID, default: ""]
                let separator = current.isEmpty || current.last?.isWhitespace == true ? "" : " "
                drafts.text[threadID] = current + separator + text
            }
        }
        .accessibilityIdentifier(AccessibilityID.clewVoiceButton)
    }
}
