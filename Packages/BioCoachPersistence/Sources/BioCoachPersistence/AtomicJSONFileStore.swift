import Foundation

/// Shared atomic file-protected JSON persistence helper for single-document Bio-Coach stores.
struct AtomicJSONFileStore<Value: Codable & Sendable>: Sendable {
    let file: URL

    func write(_ value: Value?) throws {
        guard let value else {
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
            return
        }
        let data = try JSONEncoder().encode(value)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func read() throws -> Value? {
        do {
            let data = try Data(contentsOf: file)
            return try JSONDecoder().decode(Value.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }
}
