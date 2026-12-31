public import BioCoachDomain
public import Foundation

public actor CoachHealthRecordRepository {
    public static let local = CoachHealthRecordRepository(file: URL.applicationSupportDirectory
        .appending(path: "BioCoach/coach-health.json"))
    private let store: AtomicJSONFileStore<[CoachHealthRecord]>?
    private var memory: [CoachHealthRecord] = []

    public init(file: URL?) {
        store = file.map { AtomicJSONFileStore(file: $0) }
    }

    public func records() throws -> [CoachHealthRecord] {
        try store?.read() ?? memory
    }

    @discardableResult
    public func replace(
        id: UUID,
        expected: CoachHealthRecord?,
        with next: CoachHealthRecord?
    ) throws -> Bool {
        var current = try records()
        guard current.first(where: { $0.id == id }) == expected, next.map({ $0.id == id }) != false else {
            return false
        }
        current.removeAll { $0.id == id }
        if let next {
            current.append(next)
        }
        if let store {
            try store.write(current)
        } else {
            memory = current
        }
        return true
    }
}
