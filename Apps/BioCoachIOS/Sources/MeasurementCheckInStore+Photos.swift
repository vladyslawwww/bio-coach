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

    func deletePhoto(_ id: UUID, checkInID: UUID) async {
        let previousCheckIn = snapshot.checkIns.first { $0.id == checkInID }
        do {
            try await repository.removePhoto(id, from: checkInID)
        } catch {
            status = "Photo could not be deleted."
            return
        }
        do {
            try await photoStore.delete(id)
        } catch {
            await restorePhotoLink(previousCheckIn)
            return
        }
        photoImages[id] = nil
        await refresh()
        status = "Photo deleted from this device."
    }

    private func restorePhotoLink(_ checkIn: MeasurementCheckIn?) async {
        if let checkIn {
            do {
                try await repository.save(checkIn)
            } catch {
                await refresh()
                status = "The photo is still on this device, but its check-in link could not be restored."
                return
            }
        }
        await refresh()
        status = "Photo could not be deleted from this device."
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
