import Foundation

/// Folds TinyASR session events into final text.
struct TinyASRTranscript {
    private struct Event: Decodable {
        let type: String
        let words: [Word]?
    }

    private struct Word: Decodable {
        let text: String
        /// True when the word attaches to the previous one without a space.
        let join: Bool?
    }

    private var words: [Word] = []

    mutating func apply(_ json: String?) throws {
        guard let json else { return }
        let events: [Event]
        do {
            events = try JSONDecoder().decode([Event].self, from: Data(json.utf8))
        } catch {
            throw VoiceInputError.recognizerFailed("unreadable recognizer output")
        }
        for event in events {
            switch event.type {
            case "commit": words += event.words ?? []
            case "replace": words = event.words ?? []
            default: break
            }
        }
    }

    var text: String {
        words.reduce(into: "") { text, word in
            if !text.isEmpty, word.join != true {
                text += " "
            }
            text += word.text
        }
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
