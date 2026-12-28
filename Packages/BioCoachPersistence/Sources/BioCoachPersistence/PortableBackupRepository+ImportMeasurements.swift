import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func applyMeasurement(_ record: PortableBackup.Record) async throws {
        let checkIn = try decode(record, as: MeasurementCheckIn.self)
        guard
            record.id == "measurement:\(checkIn.id.uuidString)",
            checkIn.readings.allSatisfy({ $0.source == .manualEntry })
        else { throw PortableBackupError.invalidRecord }
        try await measurements.save(MeasurementCheckIn(
            id: checkIn.id,
            scheduledAt: checkIn.scheduledAt,
            readings: checkIn.readings,
            progressPhotoIDs: [],
            skippedPhoto: checkIn.skippedPhoto,
            completedAt: checkIn.completedAt
        ))
    }

    func applyMeasurementSelection(_ record: PortableBackup.Record) async throws {
        let selection = try decode(record, as: MeasurementReadingSelection.self)
        let expectedID = "measurement-selection:\(selection.checkInID.uuidString):\(selection.kind.rawValue)"
        let snapshot = try await measurements.snapshot()
        guard
            record.id == expectedID,
            snapshot.checkIns.first(where: { $0.id == selection.checkInID })?.readings.contains(where: {
                $0.id == selection.readingID && $0.kind == selection.kind && $0.source == .manualEntry
            }) == true
        else { throw PortableBackupError.invalidRecord }
        try await measurements.select(selection.readingID, for: selection.checkInID, kind: selection.kind)
    }

    func importProgressPhoto(_ record: PortableBackup.Record) async throws {
        guard let bytes = record.photos[.progress] else { return }
        let reference = try decode(record, as: PortableProgressPhotoReference.self)
        guard record.id == "progress-photo:\(reference.photoID.uuidString)" else {
            throw PortableBackupError.invalidRecord
        }
        let current = try await measurements.snapshot()
        guard let checkIn = current.checkIns.first(where: { $0.id == reference.checkInID }) else {
            throw PortableBackupError.invalidRecord
        }
        let photo = ProgressPhotoReference(
            id: reference.photoID,
            checkInID: reference.checkInID,
            capturedAt: reference.capturedAt
        )
        try await progressPhotos.save(bytes, as: photo)
        let updated = MeasurementCheckIn(
            id: checkIn.id,
            scheduledAt: checkIn.scheduledAt,
            readings: checkIn.readings,
            progressPhotoIDs: Array(Set(checkIn.progressPhotoIDs + [reference.photoID])).sorted {
                $0.uuidString < $1.uuidString
            },
            skippedPhoto: checkIn.skippedPhoto,
            completedAt: checkIn.completedAt
        )
        try await measurements.save(updated)
    }
}
