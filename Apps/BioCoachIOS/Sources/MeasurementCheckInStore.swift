import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

struct MeasurementEntryDraft {
    let id: UUID
    let date: Date
    let weight: Double?
    let waist: Double?
    let hip: Double?
    let appleHealthWeight: BodyMassSample?
    let photoIDs: [UUID]
    let skippedPhoto: Bool
}

@MainActor
@Observable
final class MeasurementCheckInStore {
    private(set) var snapshot = MeasurementCheckInSnapshot()
    private(set) var photoImages: [UUID: UIImage] = [:]
    private(set) var status: String?
    private let repository: any MeasurementCheckInStoring
    private let photoStore: LocalProgressPhotoStore
    private let healthSource: (any HealthDataSourceProtocol)?

    init(
        repository: any MeasurementCheckInStoring = MeasurementCheckInRepository.local,
        photoStore: LocalProgressPhotoStore = .local,
        healthSource: (any HealthDataSourceProtocol)? = nil
    ) {
        self.repository = repository
        self.photoStore = photoStore
        self.healthSource = healthSource
    }

    func refresh() async {
        do {
            snapshot = try await repository.snapshot()
            for photoID in snapshot.checkIns.flatMap(\.progressPhotoIDs) {
                do {
                    let data = try await photoStore.load(photoID)
                    if let image = UIImage(data: data) {
                        photoImages[photoID] = image
                    }
                } catch {
                    status = "A saved photo could not be opened."
                }
            }
        } catch {
            status = "Could not load measurement check-ins."
        }
    }

    func saveSchedule(weekdays: Set<Int>, minuteOfDay: Int) async {
        do {
            try await repository.saveSchedule(MeasurementCheckInSchedule(
                weekdays: weekdays,
                minuteOfDay: minuteOfDay
            ))
            await refresh()
            status = "Check-in schedule saved."
        } catch {
            status = "Choose at least one day and a valid time."
        }
    }

    func latestAppleHealthWeight(near date: Date) async -> BodyMassSample? {
        guard let healthSource else { status = "Apple Health is unavailable."; return nil }
        do {
            let dayStart = Calendar.current.startOfDay(for: date)
            let samples = try await healthSource.fetchBodyMass(
                from: dayStart,
                to: date
            )
            return samples.max { $0.recordedAt < $1.recordedAt }
        } catch {
            status = "Could not read weigh-ins from Apple Health."
            return nil
        }
    }

    func saveCheckIn(_ draft: MeasurementEntryDraft) async {
        do {
            var readings: [BodyMeasurementReading] = []
            for (kind, value) in [
                (BodyMeasurementKind.weight, draft.weight),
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
        } catch {
            status = "Check the measurement values and try again."
        }
    }

    func savePhoto(_ data: Data, checkInID: UUID, capturedAt: Date) async -> UUID? {
        let reference = ProgressPhotoReference(checkInID: checkInID, capturedAt: capturedAt)
        do {
            try await photoStore.save(data, as: reference)
            if let image = UIImage(data: data) {
                photoImages[reference.id] = image
            }
            status = nil
            return reference.id
        } catch {
            status = "Photo could not be saved on this device."
            return nil
        }
    }

    func select(_ reading: BodyMeasurementReading) async {
        do {
            try await repository.select(reading.id, for: reading.checkInID, kind: reading.kind)
            await refresh()
        } catch {
            status = "Could not update the reading used for this trend."
        }
    }

    func deletePhoto(_ id: UUID, checkInID: UUID) async {
        do {
            try await photoStore.delete(id)
            try await repository.removePhoto(id, from: checkInID)
            photoImages[id] = nil
            await refresh()
            status = "Photo deleted from this device."
        } catch {
            status = "Photo could not be deleted."
        }
    }

    func photoImportFailed() {
        status = "Photo could not be read from the photo library."
    }
}
