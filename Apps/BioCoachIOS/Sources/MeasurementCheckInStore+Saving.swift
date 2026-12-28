import BioCoachDomain
import BioCoachPersistence
import Foundation

extension MeasurementCheckInStore {
    @discardableResult
    func saveCheckIn(_ draft: MeasurementEntryDraft) async -> Bool {
        do {
            var readings: [BodyMeasurementReading] = []
            for (kind, value) in [
                (BodyMeasurementKind.weight, draft.weight),
                (.bodyFatPercent, draft.bodyFatPercent),
                (.waist, draft.waist),
                (.hip, draft.hip),
            ] {
                if let value {
                    try readings.append(BodyMeasurementReading(
                        checkInID: draft.id,
                        kind: kind,
                        value: value,
                        recordedAt: draft.date,
                        source: .manualEntry
                    ))
                }
            }
            if let appleHealthWeight = draft.appleHealthWeight {
                try readings.append(BodyMeasurementReading(
                    id: appleHealthWeight.id,
                    checkInID: draft.id,
                    kind: .weight,
                    value: appleHealthWeight.weightKg,
                    recordedAt: appleHealthWeight.recordedAt,
                    source: appleHealthWeight.source
                ))
            }
            try await repository.save(MeasurementCheckIn(
                id: draft.id,
                scheduledAt: draft.date,
                readings: readings,
                progressPhotoIDs: draft.photoIDs,
                skippedPhoto: draft.skippedPhoto,
                completedAt: draft.date
            ))
            await refresh()
            status = "Measurements saved."
            return true
        } catch {
            status = "Check the measurement values and try again."
            return false
        }
    }
}
