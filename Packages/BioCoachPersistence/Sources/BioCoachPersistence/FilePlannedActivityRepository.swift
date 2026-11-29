public import BioCoachDomain
public import Foundation

/// Local-first atomic JSON file repository persisting planned activity blocks across app relaunches.
public actor FilePlannedActivityRepository: PlannedActivityRepositoryProtocol {
    private let storageURL: URL
    private var cache: [UUID: PlannedActivityBlock]?

    public static func defaultStorageURL() -> URL {
        let baseDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return baseDir
            .appendingPathComponent("BioCoach", isDirectory: true)
            .appendingPathComponent("planned-activities.json", isDirectory: false)
    }

    public init(storageURL: URL = FilePlannedActivityRepository.defaultStorageURL()) {
        self.storageURL = storageURL
    }

    public func save(_ block: PlannedActivityBlock) async throws {
        let current = try loadIfNeeded()
        let next = try PlannedActivityStoreMutation.inserting(block, into: current)
        try persist(next)
        cache = next
    }

    public func update(_ block: PlannedActivityBlock) async throws {
        let current = try loadIfNeeded()
        let next = try PlannedActivityStoreMutation.updating(block, in: current)
        try persist(next)
        cache = next
    }

    public func fetchAll() async throws -> [PlannedActivityBlock] {
        let current = try loadIfNeeded()
        return PlannedActivityStoreMutation.sortedBlocks(current)
    }

    public func fetch(from startDate: Date, to endDate: Date) async throws -> [PlannedActivityBlock] {
        let all = try await fetchAll()
        return PlannedActivityStoreMutation.filterRange(all, from: startDate, to: endDate)
    }

    @discardableResult
    public func delete(id: UUID) async throws -> PlannedActivityBlock {
        let current = try loadIfNeeded()
        let result = try PlannedActivityStoreMutation.deleting(id: id, from: current)
        try persist(result.next)
        cache = result.next
        return result.removed
    }

    public func restore(_ block: PlannedActivityBlock) async throws {
        try await save(block)
    }

    private func loadIfNeeded() throws -> [UUID: PlannedActivityBlock] {
        if let cache {
            return cache
        }
        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            let empty: [UUID: PlannedActivityBlock] = [:]
            cache = empty
            return empty
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let blocks = try decoder.decode([PlannedActivityBlock].self, from: data)
            let indexed = Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, $0) })
            cache = indexed
            return indexed
        } catch {
            throw PlannedActivityRepositoryError.storageReadFailed(error.localizedDescription)
        }
    }

    private func persist(_ storage: [UUID: PlannedActivityBlock]) throws {
        let ordered = PlannedActivityStoreMutation.sortedBlocks(storage)
        do {
            let directory = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(ordered)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            throw PlannedActivityRepositoryError.storageWriteFailed(error.localizedDescription)
        }
    }
}
