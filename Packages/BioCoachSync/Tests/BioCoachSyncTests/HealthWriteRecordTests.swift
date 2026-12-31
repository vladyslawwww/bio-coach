import BioCoachDomain
import BioCoachSync
import Foundation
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
}
