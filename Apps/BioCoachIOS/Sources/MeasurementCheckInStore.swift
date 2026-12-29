import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

struct MeasurementEntryDraft {
    let id: UUID
    let date: Date
    let weight: Double?
    let bodyFatPercent: Double?
    let waist: Double?
    let hip: Double?
    let appleHealthWeight: BodyMassSample?
    let photoIDs: [UUID]
    let skippedPhoto: Bool

    init(
        id: UUID,
        date: Date,
        weight: Double?,
        bodyFatPercent: Double? = nil,
        waist: Double?,
        hip: Double?,
        appleHealthWeight: BodyMassSample?,
        photoIDs: [UUID],
        skippedPhoto: Bool
    ) {
        self.id = id
        self.date = date
        self.weight = weight
        self.bodyFatPercent = bodyFatPercent
        self.waist = waist
        self.hip = hip
        self.appleHealthWeight = appleHealthWeight
        self.photoIDs = photoIDs
        self.skippedPhoto = skippedPhoto
    }
}

@MainActor
@Observable
final class MeasurementCheckInStore {
    var snapshot = MeasurementCheckInSnapshot()
    var photoImages: [UUID: UIImage] = [:]
    var status: String?
    let repository: any MeasurementCheckInStoring
    let photoStore: LocalProgressPhotoStore
    let healthSource: (any HealthDataSourceProtocol)?

    init(
        repository: any MeasurementCheckInStoring = MeasurementCheckInRepository.local,
        photoStore: LocalProgressPhotoStore = .local,
        healthSource: (any HealthDataSourceProtocol)? = nil
    ) {
        self.repository = repository
        self.photoStore = photoStore
        self.healthSource = healthSource
    }
}
