import BioCoachDomain
import Foundation

enum TrainingHistoryRevision {
    static func make(for history: [WorkoutSession]) -> String {
        var value: UInt64 = 14_695_981_039_346_656_037
        let canonical = history.sorted(by: WorkoutSession.chronologicalOrder).map { session in
            let sets = session.sets.map { set in
                [
                    set.id.uuidString,
                    Data(set.exerciseName.utf8).base64EncodedString(),
                    String(set.loadKg.bitPattern),
                    String(set.reps),
                    String(set.rir),
                    String(set.mindMuscleConnection),
                    String(set.perceivedTension),
                ].joined(separator: ":")
            }.joined(separator: ",")
            return [
                session.id.uuidString,
                String(session.startedAt.timeIntervalSince1970.bitPattern),
                String(session.durationMinutes),
                String(session.isMinimumViableSession),
                String(session.isGymVisit),
                String(session.isShortened),
                session.source.rawValue,
                sets,
            ].joined(separator: "|")
        }.joined(separator: "\n")
        for byte in canonical.utf8 {
            value = (value ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return String(value, radix: 16)
    }
}
