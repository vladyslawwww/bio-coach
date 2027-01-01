public import Foundation
public import SwiftData

/// The app's one on-device database. Each repository works on its own table.
public enum SpindleDatabase {
    private static var schema: Schema {
        Schema([HealthSnapshotEntity.self, FoodEntity.self, FoodEntryEntity.self])
    }

    public static func makeDefaultContainer(inMemoryOnly: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemoryOnly,
            groupContainer: .none,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    public static func makeFileContainer(at url: URL) throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
