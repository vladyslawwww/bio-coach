import Foundation

enum JSONFileStorage {
    static func read<Value: Decodable>(
        _ type: Value.Type,
        from file: URL,
        default defaultValue: @autoclosure () -> Value
    ) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return defaultValue()
        }
    }

    static func write(_ value: some Encodable, to file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let options: Data.WritingOptions
        #if os(iOS)
            options = [.atomic, .completeFileProtection]
        #else
            options = [.atomic]
        #endif
        try JSONEncoder().encode(value).write(to: file, options: options)
    }
}
