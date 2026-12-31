/// A question that can be answered in Coach with a suggested option or free text.
public struct CoachQuestion: Codable, Equatable, Sendable {
    public let prompt: String
    public let options: [String]

    public init(prompt: String, options: [String]) {
        self.prompt = prompt
        self.options = options
    }
}
