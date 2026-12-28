import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

extension MeasurementCheckInStore {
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
            try await repository.removePhoto(id, from: checkInID)
            do {
                try await photoStore.delete(id)
            } catch {
                // Metadata link is already removed so the gallery stays consistent.
            }
            photoImages[id] = nil
            await refresh()
            status = "Photo deleted from this device."
        } catch {
            status = "Photo could not be deleted."
        }
    }

    func rollbackStagedPhoto(_ id: UUID) async {
        do {
            try await photoStore.delete(id)
        } catch {}
        photoImages[id] = nil
    }

    func photoImportFailed() {
        status = "Photo could not be read from the photo library."
    }
}
