/// An undo step that applies only while the value it changed is still the current one.
public struct GuardedUndo<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public let expected: Value?
    public let previous: Value?

    public init(expected: Value?, previous: Value?) {
        self.expected = expected
        self.previous = previous
    }

    /// Returns false after any later edit, so undo cannot discard it.
    public func applies(to current: Value?) -> Bool {
        current == expected
    }
}
