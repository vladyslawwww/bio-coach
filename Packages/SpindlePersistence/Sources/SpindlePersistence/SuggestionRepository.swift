public import Foundation
public import SpindleDomain

public actor SuggestionRepository {
    private let store: AtomicJSONFileStore<SuggestionMemory>?
    private var memory = SuggestionMemory()

    public init(file: URL? = nil) {
        store = file.map { AtomicJSONFileStore(file: $0) }
    }

    public static var local: SuggestionRepository {
        SuggestionRepository(
            file: URL.applicationSupportDirectory.appending(path: "Spindle/suggestions.json")
        )
    }

    public func load() throws -> SuggestionMemory {
        try store?.read() ?? memory
    }

    public func save(_ next: SuggestionMemory) throws {
        if let store {
            try store.write(next)
        } else {
            memory = next
        }
    }
}
