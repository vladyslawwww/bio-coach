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
