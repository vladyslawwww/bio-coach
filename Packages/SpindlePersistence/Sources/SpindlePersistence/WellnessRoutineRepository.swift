public import Foundation
public import SpindleDomain

/// Keeps water, caffeine, supplements and pauses in one file that the app and its widgets share.
/// Passing `nil` as the file keeps everything in memory for tests and previews.
public actor WellnessRoutineRepository {
    private let file: URL?
    private var memory = WellnessRoutineSnapshot()

    public init(file: URL?) {
        self.file = file
    }

    public static var local: WellnessRoutineRepository {
        WellnessRoutineRepository(file: URL.applicationSupportDirectory
            .appending(path: "Spindle/wellness.json"))
    }

    public func snapshot() throws -> WellnessRoutineSnapshot {
        try withFileLock { try read() }
    }

    /// Reads the latest saved state, changes it and saves it, without another writer in between.
    @discardableResult
    public func update<Result: Sendable>(
        _ change: @Sendable (inout WellnessRoutineSnapshot) throws -> Result
    ) throws -> Result {
        try withFileLock {
            var snapshot = try read()
            let result = try change(&snapshot)
            try write(snapshot)
            return result
        }
    }

    private func withFileLock<T>(_ body: () throws -> T) throws -> T {
        guard let file else { return try body() }
        let fileLock = CanonicalFileLockRegistry.shared.lock(for: file)
        fileLock.lock()
        defer { fileLock.unlock() }
        return try body()
    }

    private func read() throws -> WellnessRoutineSnapshot {
        guard let file else { return memory }
        do {
            return try JSONDecoder().decode(WellnessRoutineSnapshot.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return WellnessRoutineSnapshot()
        }
    }

    private func write(_ snapshot: WellnessRoutineSnapshot) throws {
        guard let file else {
            memory = snapshot
            return
        }
        try JSONFileStorage.write(snapshot, to: file)
    }
}
