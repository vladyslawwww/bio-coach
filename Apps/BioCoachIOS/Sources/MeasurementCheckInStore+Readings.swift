import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

extension MeasurementCheckInStore {
    func refresh() async {
        do {
            snapshot = try await repository.snapshot()
            for photoID in snapshot.checkIns.flatMap(\.progressPhotoIDs) {
                await loadPhoto(photoID)
            }
        } catch {
            status = "Could not load measurement check-ins."
        }
    }

    private func loadPhoto(_ photoID: UUID) async {
        do {
            let data = try await photoStore.load(photoID)
            if let image = UIImage(data: data) {
                photoImages[photoID] = image
            }
        } catch {
            status = "A saved photo could not be opened."
        }
    }
}
