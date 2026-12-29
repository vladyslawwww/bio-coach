public import BioCoachDomain
public import Foundation

public actor ProgressGoalRepository {
    private let store: AtomicJSONFileStore<ProgressGoals>?
    private var memory = ProgressGoals()

    public init(file: URL? = nil) {
        store = file.map { AtomicJSONFileStore(file: $0) }
    }

    public static var local: ProgressGoalRepository {
        ProgressGoalRepository(file: URL.applicationSupportDirectory
            .appending(path: "BioCoach/progress-goals.json"))
    }

    public func load() throws -> ProgressGoals {
        try store?.read() ?? memory
    }

    @discardableResult
    public func replace(_ goals: ProgressGoals, ifCurrent expected: ProgressGoals) throws -> Bool {
        guard goals.isValid, try load() == expected else { return false }
        if let store {
            try store.write(goals)
        } else {
            memory = goals
        }
        return true
    }
}
