public import Foundation
public import SpindleDomain

public actor BodyGoalRepository {
    private let store: AtomicJSONFileStore<BodyGoal>?
    private var memory: BodyGoal?

    public init(file: URL? = nil, initial: BodyGoal? = nil) {
        store = file.map { AtomicJSONFileStore(file: $0) }
        memory = initial
    }

    public static var local: BodyGoalRepository {
        BodyGoalRepository(file: URL.applicationSupportDirectory.appending(path: "Spindle/body-goal.json"))
    }

    public func load() throws -> BodyGoal? {
        guard let store else { return memory }
        return try store.read()
    }

    @discardableResult
    public func replace(_ goal: BodyGoal?, ifCurrent expected: BodyGoal?) throws -> Bool {
        guard try load() == expected else { return false }
        if let store {
            try store.write(goal)
        } else {
            memory = goal
        }
        return true
    }
}
