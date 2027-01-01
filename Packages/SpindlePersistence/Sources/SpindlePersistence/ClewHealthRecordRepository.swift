public import Foundation
public import SpindleDomain

public actor ClewHealthRecordRepository {
    public static let local = ClewHealthRecordRepository(file: URL.applicationSupportDirectory
        .appending(path: "Spindle/health-records.json"))
    private let store: AtomicJSONFileStore<[ClewHealthRecord]>?
    private var memory: [ClewHealthRecord] = []

    public init(file: URL?) {
        store = file.map { AtomicJSONFileStore(file: $0) }
    }

    public func records() throws -> [ClewHealthRecord] {
        try store?.read() ?? memory
    }

    @discardableResult
    public func replace(
        id: UUID,
        expected: ClewHealthRecord?,
        with next: ClewHealthRecord?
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
