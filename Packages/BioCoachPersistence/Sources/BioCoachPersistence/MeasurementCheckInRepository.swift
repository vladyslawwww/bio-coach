public import BioCoachDomain
public import Foundation

public protocol MeasurementCheckInStoring: Sendable {
    func snapshot() async throws -> MeasurementCheckInSnapshot
    func importBodyMass(_ samples: [BodyMassSample]) async throws -> Bool
    func saveSchedule(_ schedule: MeasurementCheckInSchedule?) async throws
    func save(_ checkIn: MeasurementCheckIn) async throws
    func replaceReading(
        checkInID: UUID, id: UUID, expected: BodyMeasurementReading?, replacement: BodyMeasurementReading?
    ) async throws -> Bool
    func delete(id: UUID) async throws
    func select(_ readingID: UUID, for checkInID: UUID, kind: BodyMeasurementKind) async throws
    func removePhoto(_ photoID: UUID, from checkInID: UUID) async throws
}

/// Local archive for check-in metadata. Photo bytes are kept by LocalProgressPhotoStore, never here.
public actor MeasurementCheckInRepository: MeasurementCheckInStoring {
    private struct Archive: Codable {
        var snapshot = MeasurementCheckInSnapshot()
    }

    private let file: URL?
    private var memory = MeasurementCheckInSnapshot()

    public init(file: URL?) {
        self.file = file
    }

    public static var local: MeasurementCheckInRepository {
        MeasurementCheckInRepository(
            file: URL.applicationSupportDirectory.appending(path: "BioCoach/measurement-check-ins.json")
        )
    }

    public func snapshot() throws -> MeasurementCheckInSnapshot {
        try read()
    }

    /// Imports each source sample once, even when it was previously attached to a manual check-in.
    public func importBodyMass(_ samples: [BodyMassSample]) throws -> Bool {
        let current = try read()
        var known = Set(current.checkIns.flatMap { $0.readings.map(\.id) })
        let additions = try samples.compactMap { sample -> MeasurementCheckIn? in
            guard known.insert(sample.id).inserted else { return nil }
            let reading = try BodyMeasurementReading(
                id: sample.id,
                checkInID: sample.id,
                kind: .weight,
                value: sample.weightKg,
                recordedAt: sample.recordedAt,
                source: sample.source
            )
            return MeasurementCheckIn(
                id: sample.id,
                scheduledAt: sample.recordedAt,
                readings: [reading],
                completedAt: sample.recordedAt
            )
        }
        guard !additions.isEmpty else { return false }
        try write(MeasurementCheckInSnapshot(
            schedule: current.schedule,
            checkIns: current.checkIns + additions,
            selections: current.selections
        ))
        return true
    }

    public func saveSchedule(_ schedule: MeasurementCheckInSchedule?) throws {
        let current = try read()
        try write(MeasurementCheckInSnapshot(
            schedule: schedule,
            checkIns: current.checkIns,
            selections: current.selections
        ))
    }

    public func save(_ checkIn: MeasurementCheckIn) throws {
        let current = try read()
        let retained = current.checkIns.filter { $0.id != checkIn.id }
        try write(MeasurementCheckInSnapshot(
            schedule: current.schedule,
            checkIns: retained + [checkIn],
            selections: current.selections
        ))
    }

    public func replaceReading(
        checkInID: UUID, id: UUID, expected: BodyMeasurementReading?, replacement: BodyMeasurementReading?
    ) throws -> Bool {
        let current = try read()
        guard
            let checkIn = current.checkIns.first(where: { $0.id == checkInID }),
            checkIn.readings.first(where: { $0.id == id }) == expected,
            replacement.map({ $0.id == id && $0.checkInID == checkInID }) != false
        else { return false }
        var readings = checkIn.readings.filter { $0.id != id }
        if let replacement {
            readings.append(replacement)
        }
        try save(MeasurementCheckIn(
            id: checkIn.id,
            scheduledAt: checkIn.scheduledAt,
            readings: readings,
            progressPhotoIDs: checkIn.progressPhotoIDs,
            skippedPhoto: checkIn.skippedPhoto,
            completedAt: checkIn.completedAt
        ))
        return true
    }

    public func delete(id: UUID) throws {
        let current = try read()
        let retained = current.checkIns.filter { $0.id != id }
        let retainedSelections = current.selections.filter { $0.checkInID != id }
        try write(MeasurementCheckInSnapshot(
            schedule: current.schedule,
            checkIns: retained,
            selections: retainedSelections
        ))
    }

    public func select(_ readingID: UUID, for checkInID: UUID, kind: BodyMeasurementKind) throws {
        try write(read().select(readingID, for: checkInID, kind: kind))
    }

    public func removePhoto(_ photoID: UUID, from checkInID: UUID) throws {
        let current = try read()
        let updated = current.checkIns.map { checkIn in
            guard checkIn.id == checkInID else { return checkIn }
            return MeasurementCheckIn(
                id: checkIn.id,
                scheduledAt: checkIn.scheduledAt,
                readings: checkIn.readings,
                progressPhotoIDs: checkIn.progressPhotoIDs.filter { $0 != photoID },
                skippedPhoto: checkIn.skippedPhoto,
                completedAt: checkIn.completedAt
            )
        }
        try write(MeasurementCheckInSnapshot(
            schedule: current.schedule,
            checkIns: updated,
            selections: current.selections
        ))
    }

    private func read() throws -> MeasurementCheckInSnapshot {
        guard let file else { return memory }
        return try JSONFileStorage.read(Archive.self, from: file, default: Archive()).snapshot
    }

    private func write(_ snapshot: MeasurementCheckInSnapshot) throws {
        guard let file else { memory = snapshot; return }
        try JSONFileStorage.write(Archive(snapshot: snapshot), to: file)
    }
}

/// Stores image bytes in a backup-excluded application-support directory, outside synced records.
public actor LocalProgressPhotoStore {
    private let directory: URL
    private let fileManager: FileManager

    public init(directory: URL, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    public static var local: LocalProgressPhotoStore {
        LocalProgressPhotoStore(directory: URL.applicationSupportDirectory
            .appending(path: "BioCoach/PrivateProgressPhotos", directoryHint: .isDirectory))
    }

    public func save(_ data: Data, as photo: ProgressPhotoReference) throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        var directoryValues = URLResourceValues()
        directoryValues.isExcludedFromBackup = true
        var protectedDirectory = directory
        try protectedDirectory.setResourceValues(directoryValues)
        let destination = fileURL(for: photo.id)
        try data.write(to: destination, options: .atomic)
        var fileValues = URLResourceValues()
        fileValues.isExcludedFromBackup = true
        var protectedFile = destination
        try protectedFile.setResourceValues(fileValues)
    }

    public func load(_ id: UUID) throws -> Data {
        try Data(contentsOf: fileURL(for: id))
    }

    public func delete(_ id: UUID) throws {
        let file = fileURL(for: id)
        if fileManager.fileExists(atPath: file.path) {
            try fileManager.removeItem(at: file)
        }
    }

    private func fileURL(for id: UUID) -> URL {
        directory.appending(path: "\(id.uuidString).photo")
    }
}
