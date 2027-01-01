/// A question that can be answered in Clew with a suggested option or free text.
public struct ClewQuestion: Codable, Equatable, Sendable {
    public let prompt: String
    public let options: [String]

    public init(prompt: String, options: [String]) {
        self.prompt = prompt
        self.options = options
    }
}
