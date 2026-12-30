import BioCoachDomain
import Foundation
import Testing

@Suite("Measurement check-ins")
struct MeasurementCheckInTests {
    @Test("AC-1: schedule is configurable and a skipped photo does not block completion")
    func scheduleAndSkipPhoto() throws {
        let schedule = try MeasurementCheckInSchedule(weekdays: [2, 5], minuteOfDay: 510)
        let checkIn = MeasurementCheckIn(
            id: UUID(),
            scheduledAt: Date(timeIntervalSince1970: 1_760_000_000),
            readings: [],
            skippedPhoto: true,
            completedAt: Date(timeIntervalSince1970: 1_760_000_060)
        )

        #expect(schedule.weekdays == [2, 5])
        #expect(schedule.minuteOfDay == 510)
        #expect(checkIn.skippedPhoto)
        #expect(checkIn.completedAt != nil)
    }

    @Test("AC-1: manual weigh-in wins by default and selecting Health updates one trend point")
    func selectingOverlappingWeightRecomputesTrendWithoutDoubleCounting() throws {
        let checkInID = UUID()
        let manual = try BodyMeasurementReading(
            checkInID: checkInID,
            kind: .weight,
            value: 70.4,
            recordedAt: Date(timeIntervalSince1970: 1_760_000_000),
            source: .manualEntry
        )
        let health = try BodyMeasurementReading(
            checkInID: checkInID,
            kind: .weight,
            value: 71.0,
            recordedAt: Date(timeIntervalSince1970: 1_760_000_010),
            source: .appleHealth
        )
        let checkIn = MeasurementCheckIn(
            id: checkInID,
            scheduledAt: Date(timeIntervalSince1970: 1_760_000_000),
            readings: [manual, health]
        )
        let initial = MeasurementCheckInSnapshot(checkIns: [checkIn])
        #expect(initial.selectedTrend(for: .weight).map(\.id) == [manual.id])

        let selected = try initial.select(health.id, for: checkInID, kind: .weight)
        #expect(selected.selectedTrend(for: .weight).map(\.id) == [health.id])
        #expect(selected.selectedTrend(for: .weight).map(\.value) == [71.0])
        #expect(selected.checkIns.first?.readings.count == 2)
    }

    @Test("AC-1: a reading outside the check-in cannot be selected")
    func selectionRejectsUnknownReading() throws {
        let checkInID = UUID()
        let reading = try BodyMeasurementReading(
            id: UUID(),
            checkInID: checkInID,
            kind: .weight,
            value: 70,
            recordedAt: Date(timeIntervalSince1970: 1_760_000_000),
            source: .appleHealth
        )
        let snapshot = MeasurementCheckInSnapshot(checkIns: [
            MeasurementCheckIn(id: checkInID, scheduledAt: reading.recordedAt, readings: [reading]),
        ])

        #expect(throws: DomainValidationError.invalidMeasurementSelection) {
            try snapshot.select(UUID(), for: checkInID, kind: .weight)
        }
    }

    @Test("Preserves a tape method only on body fat readings")
    func tapeMethodAppliesOnlyToBodyFat() throws {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let bodyFat = try BodyMeasurementReading(
            checkInID: UUID(),
            kind: .bodyFatPercent,
            value: 20,
            recordedAt: date,
            source: .manualEntry,
            tapeMethod: .navyMen
        )
        let weight = try BodyMeasurementReading(
            checkInID: UUID(),
            kind: .weight,
            value: 70,
            recordedAt: date,
            source: .manualEntry,
            tapeMethod: .navyMen
        )

        #expect(bodyFat.tapeMethod == .navyMen)
        #expect(weight.tapeMethod == nil)
    }

    @Test func zeroBodyMassIsInvalid() {
        #expect(throws: DomainValidationError.invalidBodyMeasurement) {
            try BodyMassSample(
                id: UUID(),
                weightKg: 0,
                recordedAt: Date(timeIntervalSince1970: 0),
                source: .appleHealth
            )
        }
    }

    @Test func measurementUnitsMatchTheirKinds() {
        #expect(BodyMeasurementKind.weight.unit == "kg")
        #expect(BodyMeasurementKind.waist.unit == "cm")
        #expect(BodyMeasurementKind.hip.unit == "cm")
        #expect(BodyMeasurementKind.bodyFatPercent.accepts(100))
        #expect(!BodyMeasurementKind.bodyFatPercent.accepts(100.1))
    }
}
