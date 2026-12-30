import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Local measurement check-ins")
struct MeasurementCheckInRepositoryTests {
    @Test("AC-1: measurements and source choices persist; photos remain separate local bytes")
    func localMeasurementAndPhotoPersistence() async throws {
        let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let metadataFile = base.appending(path: "check-ins.json")
        let imageDirectory = base.appending(path: "photos", directoryHint: .isDirectory)
        let checkInID = UUID()
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let manual = try BodyMeasurementReading(
            checkInID: checkInID,
            kind: .weight,
            value: 70.4,
            recordedAt: date,
            source: .manualEntry
        )
        let appleHealth = try BodyMeasurementReading(
            checkInID: checkInID,
            kind: .weight,
            value: 71.0,
            recordedAt: date + 10,
            source: .appleHealth
        )
        let photo = ProgressPhotoReference(checkInID: checkInID, capturedAt: date)
        let schedule = try MeasurementCheckInSchedule(weekdays: [2, 5], minuteOfDay: 510)
        let repository = MeasurementCheckInRepository(file: metadataFile)
        let photos = LocalProgressPhotoStore(directory: imageDirectory)

        try await repository.saveSchedule(schedule)
        try await repository.save(MeasurementCheckIn(
            id: checkInID,
            scheduledAt: date,
            readings: [manual, appleHealth],
            progressPhotoIDs: [photo.id],
            skippedPhoto: false,
            completedAt: date + 20
        ))
        try await photos.save(Data([0x53, 0x59, 0x4E, 0x54, 0x48, 0x45, 0x54, 0x49, 0x43]), as: photo)
        try await repository.select(appleHealth.id, for: checkInID, kind: .weight)

        let reopened = try await MeasurementCheckInRepository(file: metadataFile).snapshot()
        #expect(reopened.schedule == schedule)
        #expect(reopened.selectedTrend(for: .weight).map(\.id) == [appleHealth.id])
        #expect(reopened.checkIns.first?.readings.count == 2)
        #expect(try await photos.load(photo.id).count == 9)

        try await photos.delete(photo.id)
        try await MeasurementCheckInRepository(file: metadataFile).removePhoto(photo.id, from: checkInID)
        #expect(try await MeasurementCheckInRepository(file: metadataFile).snapshot().checkIns.first?
            .progressPhotoIDs.isEmpty == true)
        try FileManager.default.removeItem(at: base)
    }

    @Test("Clearing the measurement schedule preserves check-ins")
    func clearSchedulePreservesCheckIns() async throws {
        let repository = MeasurementCheckInRepository(file: nil)
        let checkIn = MeasurementCheckIn(scheduledAt: Date(timeIntervalSince1970: 1_760_000_000))
        let schedule = try MeasurementCheckInSchedule(
            weekdays: [2],
            minuteOfDay: 480,
            includesProgressPhoto: false
        )
        try await repository.save(checkIn)
        try await repository.saveSchedule(schedule)
        try await repository.saveSchedule(nil)
        let cleared = try await repository.snapshot()
        #expect(cleared.schedule == nil)
        #expect(cleared.checkIns == [checkIn])
        try await repository.saveSchedule(schedule)
        #expect(try await repository.snapshot().schedule == schedule)
    }
}
