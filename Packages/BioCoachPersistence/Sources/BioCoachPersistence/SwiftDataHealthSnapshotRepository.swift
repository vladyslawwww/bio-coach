#if canImport(SwiftData)
    public import BioCoachDomain
    public import Foundation
    public import SwiftData

    @Model
    public final class HealthSnapshotEntity {
        @Attribute(.unique) public var id: String
        public var day: Date
        public var steps: Int
        public var activeEnergyKcal: Int
        public var snapshotPayload: Data
        public var updatedAt: Date

        public init(
            id: String,
            day: Date,
            steps: Int,
            activeEnergyKcal: Int,
            snapshotPayload: Data,
            updatedAt: Date = Date()
        ) {
            self.id = id
            self.day = day
            self.steps = steps
            self.activeEnergyKcal = activeEnergyKcal
            self.snapshotPayload = snapshotPayload
            self.updatedAt = updatedAt
        }
    }

    @ModelActor
    public actor SwiftDataHealthSnapshotRepository: HealthSnapshotRepositoryProtocol {
        private let encoder = JSONEncoder()
        private let decoder = JSONDecoder()
        private var saveOperation: @Sendable (ModelContext) throws -> Void = { try $0.save() }

        public static func makeDefaultContainer(inMemoryOnly: Bool = false) throws -> ModelContainer {
            let schema = Schema([HealthSnapshotEntity.self])
            let configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: inMemoryOnly,
                groupContainer: .none,
                cloudKitDatabase: .none
            )
            return try ModelContainer(for: schema, configurations: [configuration])
        }

        public static func makeFileContainer(at url: URL) throws -> ModelContainer {
            let schema = Schema([HealthSnapshotEntity.self])
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: [configuration])
        }

        func setSaveOperation(_ operation: @escaping @Sendable (ModelContext) throws -> Void) {
            saveOperation = operation
        }

        public func upsert(_ snapshot: DailyHealthSnapshot) async throws {
            let targetId = snapshot.id
            let predicate = #Predicate<HealthSnapshotEntity> { entity in
                entity.id == targetId
            }
            var descriptor = FetchDescriptor<HealthSnapshotEntity>(predicate: predicate)
            descriptor.fetchLimit = 1

            let payload = try encoder.encode(snapshot)
            if let existing = try modelContext.fetch(descriptor).first {
                existing.day = snapshot.day
                existing.steps = snapshot.steps
                existing.activeEnergyKcal = snapshot.activeEnergyKcal
                existing.snapshotPayload = payload
                existing.updatedAt = Date()
            } else {
                let entity = HealthSnapshotEntity(
                    id: snapshot.id,
                    day: snapshot.day,
                    steps: snapshot.steps,
                    activeEnergyKcal: snapshot.activeEnergyKcal,
                    snapshotPayload: payload
                )
                modelContext.insert(entity)
            }
            try commitOrRollback()
        }

        public func fetch(id: String) async throws -> DailyHealthSnapshot? {
            let targetId = id
            let predicate = #Predicate<HealthSnapshotEntity> { entity in
                entity.id == targetId
            }
            var descriptor = FetchDescriptor<HealthSnapshotEntity>(predicate: predicate)
            descriptor.fetchLimit = 1

            guard let entity = try modelContext.fetch(descriptor).first else {
                return nil
            }
            return try decoder.decode(DailyHealthSnapshot.self, from: entity.snapshotPayload)
        }

        public func fetchAll() async throws -> [DailyHealthSnapshot] {
            let descriptor = FetchDescriptor<HealthSnapshotEntity>(sortBy: [SortDescriptor(\.day)])
            let entities = try modelContext.fetch(descriptor)
            return try entities.compactMap { entity in
                try decoder.decode(DailyHealthSnapshot.self, from: entity.snapshotPayload)
            }
        }

        public func delete(id: String) async throws {
            let targetId = id
            let predicate = #Predicate<HealthSnapshotEntity> { entity in
                entity.id == targetId
            }
            let descriptor = FetchDescriptor<HealthSnapshotEntity>(predicate: predicate)
            let entities = try modelContext.fetch(descriptor)
            for entity in entities {
                modelContext.delete(entity)
            }
            try commitOrRollback()
        }

        private func commitOrRollback() throws {
            do {
                try saveOperation(modelContext)
            } catch {
                modelContext.rollback()
                throw error
            }
        }
    }
#endif
