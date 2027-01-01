public import Foundation
public import SpindleDomain

/// Stores the gyms, their machines and the monthly fee in one file. Without a file it keeps them in memory.
public actor GymSettingsRepository {
    private let file: URL?
    private var memory = GymSettings()

    public init(file: URL?) {
        self.file = file
    }

    public static var local: GymSettingsRepository {
        GymSettingsRepository(file: URL.applicationSupportDirectory.appending(path: "Spindle/gyms.json"))
    }

    public func load() throws -> GymSettings {
        guard let file else { return memory }
        return try JSONFileStorage.read(GymSettings.self, from: file, default: GymSettings())
    }

    public func save(_ settings: GymSettings) throws {
        guard let file else {
            memory = settings
            return
        }
        try JSONFileStorage.write(settings, to: file)
    }
}
