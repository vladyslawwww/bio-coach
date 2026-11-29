#if canImport(HealthKit)
    import BioCoachDomain
    import Foundation
    import HealthKit

    enum HealthKitWorkoutQuery {
        static func strengthSessions(
            start: Date,
            end: Date,
            store: HKHealthStore
        ) async throws -> [WorkoutSession] {
            let dates = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let activities = NSCompoundPredicate(orPredicateWithSubpredicates: [
                HKQuery.predicateForWorkouts(with: .traditionalStrengthTraining),
                HKQuery.predicateForWorkouts(with: .functionalStrengthTraining),
            ])
            let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [dates, activities])
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.workout(predicate)],
                sortDescriptors: [SortDescriptor(\.startDate)]
            )
            return try await descriptor.result(for: store).map { workout in
                WorkoutSession(
                    id: workout.uuid,
                    startedAt: workout.startDate,
                    durationMinutes: Int((workout.duration / 60).rounded()),
                    sets: [],
                    source: .appleHealth
                )
            }
        }
    }
#endif
