public import Foundation

/// Portable, versioned representation of user-authored Bio-Coach data.
public struct PortableBackup: Codable, Sendable, Equatable {
    public static let currentVersion = 1
    public static let maximumBytes = 50 * 1024 * 1024
    public static let maximumRecords = 100_000

    public enum Category: String, Codable, Sendable, CaseIterable {
        case profile, settings, plans, logs, gyms, equipment, exercises
    }

    public enum PhotoClass: String, Codable, Sendable {
        case progress, exercise
    }

    /// Keys are a category-specific allowlist. Credentials and external grants have no representation.
    public struct Record: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let category: Category
        public let revision: Int
        public let updatedAt: Date
        public let fields: [String: String]
        public let photos: [PhotoClass: Data]

        public init(
            id: String,
            category: Category,
            revision: Int,
            updatedAt: Date,
            fields: [String: String],
            photos: [PhotoClass: Data] = [:]
        ) throws {
            guard
                !id.isEmpty, id.utf8.count <= 256, revision >= 0,
                fields.count <= 128,
                fields.allSatisfy({ Self.allowedFields[category, default: []].contains($0.key) }),
                photos.keys.allSatisfy({
                    $0 == .exercise ? category == .exercises || category == .equipment : category == .logs
                })
            else { throw PortableBackupError.invalidRecord }
            self.id = id
            self.category = category
            self.revision = revision
            self.updatedAt = updatedAt
            self.fields = fields
            self.photos = photos
        }

        private enum CodingKeys: String, CodingKey { case id, category, revision, updatedAt, fields, photos }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            try self.init(
                id: container.decode(String.self, forKey: .id),
                category: container.decode(Category.self, forKey: .category),
                revision: container.decode(Int.self, forKey: .revision),
                updatedAt: container.decode(Date.self, forKey: .updatedAt),
                fields: container.decode([String: String].self, forKey: .fields),
                photos: container.decodeIfPresent([PhotoClass: Data].self, forKey: .photos) ?? [:]
            )
        }

        private static let allowedFields: [Category: Set<String>] = [
            .profile: ["displayName", "units", "birthYear", "payload"],
            .settings: ["theme", "weekStart", "trainingDays", "restTimerSeconds", "payload"],
            .plans: ["name", "schedule", "goal", "notes", "payload"],
            .logs: ["date", "exerciseID", "sets", "reps", "load", "rir", "notes", "payload"],
            .gyms: ["name", "address", "membershipNotes", "payload"],
            .equipment: ["gymID", "name", "category", "available", "payload"],
            .exercises: ["name", "muscleGroups", "instructions", "equipment", "payload"],
        ]
    }

    public let version: Int
    public let records: [Record]

    public init(records: [Record]) throws {
        guard
            records.count <= Self.maximumRecords,
            Set(records.map { "\($0.category.rawValue):\($0.id)" }).count == records.count
        else {
            throw PortableBackupError.invalidArchive
        }
        version = Self.currentVersion
        self.records = records
    }

    private enum CodingKeys: String, CodingKey { case version, records }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedVersion = try container.decode(Int.self, forKey: .version)
        let decodedRecords = try container.decode([Record].self, forKey: .records)
        guard decodedVersion == Self.currentVersion else { throw PortableBackupError.invalidArchive }
        try self.init(records: decodedRecords)
    }

    public func encoded(includeProfilePhotos: Bool, includeExercisePhotos: Bool) throws -> Data {
        let selected = try Self(records: records.map { record in
            let photos = record.photos.filter { photoClass, _ in
                photoClass == .progress ? includeProfilePhotos : includeExercisePhotos
            }
            return try Record(
                id: record.id,
                category: record.category,
                revision: record.revision,
                updatedAt: record.updatedAt,
                fields: record.fields,
                photos: photos
            )
        })
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(selected)
        guard data.count <= Self.maximumBytes else { throw PortableBackupError.tooLarge }
        return data
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumBytes else { throw PortableBackupError.tooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(Self.self, from: data)
        guard
            backup.version == currentVersion, backup.records.count <= maximumRecords,
            Set(backup.records.map { "\($0.category.rawValue):\($0.id)" }).count == backup.records.count
        else {
            throw PortableBackupError.invalidArchive
        }
        return backup
    }

    /// Existing records win ties and newer revisions; divergent same-revision edits are returned for
    /// resolution.
    public func merging(into local: [Record]) throws -> MergeResult {
        guard Set(local.map { "\($0.category.rawValue):\($0.id)" }).count == local.count else {
            throw PortableBackupError.invalidArchive
        }
        var merged = Dictionary(uniqueKeysWithValues: local.map { ("\($0.category.rawValue):\($0.id)", $0) })
        var conflicts: [Conflict] = []
        for incoming in records {
            let key = "\(incoming.category.rawValue):\(incoming.id)"
            guard let current = merged[key] else { merged[key] = incoming; continue }
            if incoming.revision > current.revision {
                merged[key] = incoming
            } else if
                incoming.revision == current.revision,
                incoming.fields != current.fields || incoming.photos != current.photos
            {
                conflicts.append(Conflict(local: current, imported: incoming))
            }
        }
        return MergeResult(
            records: merged.values.sorted { ($0.category.rawValue, $0.id) < ($1.category.rawValue, $1.id) },
            conflicts: conflicts
        )
    }

    public struct MergeResult: Sendable, Equatable {
        public let records: [Record]
        public let conflicts: [Conflict]
    }

    public struct Conflict: Sendable, Equatable, Identifiable {
        public var id: String {
            "\(imported.category.rawValue):\(imported.id)"
        }

        public let local: Record
        public let imported: Record
    }
}

public enum PortableBackupError: Error, Sendable {
    case invalidRecord
    case invalidArchive
    case tooLarge
}
