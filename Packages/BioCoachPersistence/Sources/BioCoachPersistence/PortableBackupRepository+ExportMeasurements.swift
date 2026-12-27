import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func appendMeasurementRecords(
        to records: inout [PortableBackup.Record],
        at timestamp: Date,
        includeProgressPhotos: Bool
    ) async throws {
        let snapshot = try await measurements.snapshot()
        if let schedule = snapshot.schedule {
            try records.append(record(
                "measurement-schedule",
                .settings,
                revision: 0,
                updatedAt: timestamp,
                payload: PortableMeasurementSchedule(schedule)
            ))
        }
        for checkIn in snapshot.checkIns {
            let readings = checkIn.readings.filter { $0.source == .manualEntry }
            guard
                !readings.isEmpty || checkIn.skippedPhoto || includeProgressPhotos && !checkIn
                    .progressPhotoIDs.isEmpty
            else { continue }
            let portableCheckIn = MeasurementCheckIn(
                id: checkIn.id,
                scheduledAt: checkIn.scheduledAt,
                readings: readings,
                progressPhotoIDs: [],
                skippedPhoto: checkIn.skippedPhoto,
                completedAt: checkIn.completedAt
            )
            let updatedAt = checkIn.completedAt ?? checkIn.scheduledAt
            try records.append(record(
                "measurement:\(checkIn.id.uuidString)",
                .logs,
                revision: Self.revision(updatedAt),
                updatedAt: updatedAt,
                payload: portableCheckIn
            ))
            if includeProgressPhotos {
                try await appendProgressPhotos(checkIn, to: &records, at: timestamp)
            }
        }
        try appendMeasurementSelections(snapshot, to: &records)
    }

    func appendMeasurementSelections(
        _ snapshot: MeasurementCheckInSnapshot,
        to records: inout [PortableBackup.Record]
    ) throws {
        for selection in snapshot.selections {
            guard
                let checkIn = snapshot.checkIns.first(where: { $0.id == selection.checkInID }),
                let reading = checkIn.readings.first(where: {
                    $0.id == selection.readingID && $0.kind == selection.kind && $0.source == .manualEntry
                })
            else { continue }
            try records.append(record(
                "measurement-selection:\(selection.checkInID.uuidString):\(selection.kind.rawValue)",
                .logs,
                revision: Self.revision(reading.recordedAt),
                updatedAt: reading.recordedAt,
                payload: selection
            ))
        }
    }

    func appendProgressPhotos(
        _ checkIn: MeasurementCheckIn,
        to records: inout [PortableBackup.Record],
        at timestamp: Date
    ) async throws {
        for photoID in checkIn.progressPhotoIDs {
            let data = try await progressPhotos.load(photoID)
            let reference = PortableProgressPhotoReference(
                checkInID: checkIn.id,
                photoID: photoID,
                capturedAt: checkIn.scheduledAt
            )
            try records.append(record(
                "progress-photo:\(photoID.uuidString)",
                .logs,
                revision: 0,
                updatedAt: timestamp,
                payload: reference,
                photos: [.progress: data]
            ))
        }
    }
}
