import Foundation
import SpindleDomain
import SpindleSync
import Testing

struct HealthWriteRecordTests {
    private let time = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("Imported and tape-derived body-fat data do not write back")
    func writebackUsesMeasuredNativeData() throws {
        let id = UUID()
        let imported = try BodyMeasurementReading(
            checkInID: id, kind: .weight, value: 80, recordedAt: time, source: .appleHealth
        )
        let estimate = try BodyMeasurementReading(
            checkInID: id,
            kind: .bodyFatPercent,
            value: 20,
            recordedAt: time,
            source: .manualEntry,
            tapeMethod: .navyMen
        )
        let measured = try BodyMeasurementReading(
            checkInID: id, kind: .bodyFatPercent, value: 20, recordedAt: time, source: .manualEntry
        )
        #expect(HealthWriteRecord(imported) == nil)
        #expect(HealthWriteRecord(estimate) == nil)
        #expect(HealthWriteRecord(measured)?.value == 0.2)
    }

    @Test("Only food logged in Spindle is written, with its own nutrients", arguments: [
        (DataSourceKind.manualEntry, true), (.fitatuImport, false),
    ])
    func food(source: DataSourceKind, isWritten: Bool) throws {
        let facts = try FoodFacts(
            energyKcal: 60, proteinGrams: 11, carbsGrams: 4, fatGrams: 0.2, nutrients: [.calcium: 120]
        )
        let skyr = try Food(name: "Skyr", facts: facts, origin: .label)
        let entry = try FoodEntry(food: skyr, amount: 200, loggedAt: time, source: source)
        let record = HealthWriteRecord(entry)
        #expect((record != nil) == isWritten)
        guard let record else { return }
        #expect(record.syncID == "food:\(entry.id.uuidString)")
        #expect(record.start == time)
        #expect(record.end == time)
        #expect(record.food?.name == "Skyr")
        #expect(record.food?.facts.energyKcal == 120)
        #expect(record.food?.facts.nutrients == [.calcium: 240])
        let edited = try #require(HealthWriteRecord(entry.changing(amount: 100, loggedAt: time)))
        #expect(edited != record, "An edit must be written again")
        #expect(edited.syncID == record.syncID)
    }

    @Test("Workout time edits keep the HealthKit sync identity")
    func workoutTimeEdit() throws {
        let set = try ExerciseSetLog(
            exerciseName: "Squat", loadKg: 20, reps: 8, rir: 2, mindMuscleConnection: 3, perceivedTension: 3
        )
        let workout = WorkoutSession(startedAt: time, durationMinutes: 45, sets: [set], source: .appleWatch)
        let edited = try workout.replacingMetadata(
            start: time, end: time.addingTimeInterval(1200), rpe: 7, notes: "Short session"
        )
        let initial = try #require(HealthWriteRecord(workout))
        let revised = try #require(HealthWriteRecord(edited))
        #expect(initial.syncID == revised.syncID)
        #expect(revised.end.timeIntervalSince(revised.start) == 1200)
    }

    @Test("A workout can last a whole day but not longer")
    func longestWorkout() throws {
        let workout = WorkoutSession(startedAt: time, durationMinutes: 45, sets: [])
        let day = try workout.replacingMetadata(start: time, end: time + 86400, rpe: nil, notes: nil)
        #expect(day.durationMinutes == 1440)
        for end in [time + 86401, time] {
            #expect(throws: DomainValidationError.invalidClewHealthRecord) {
                try workout.replacingMetadata(start: time, end: end, rpe: nil, notes: nil)
            }
        }
    }
}
