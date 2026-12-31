#if canImport(HealthKit)
    import Foundation
    import HealthKit
    import SpindleDomain

    enum HealthKitWorkoutQuery {
        static func importedActivities(
            start: Date,
            end: Date,
            store: HKHealthStore,
            spindleBundleIdentifier: String?
        ) async throws -> [ImportedActivity] {
            let dates = HKQuery.predicateForSamples(withStart: start, end: end, options: [.strictStartDate])
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.workout(dates)],
                sortDescriptors: [SortDescriptor(\.startDate)]
            )
            return try await descriptor.result(for: store).compactMap { workout in
                if
                    workout.sourceRevision.source == .default(),
                    (workout.metadata?[HKMetadataKeySyncIdentifier] as? String)?
                        .hasPrefix("workout:") == true
                {
                    return nil
                }
                let kind: PlannedActivityKind
                switch workout.workoutActivityType {
                case .walking: kind = .walk
                case .traditionalStrengthTraining, .functionalStrengthTraining: kind = .gym
                case .running, .cycling, .swimming, .rowing, .flexibility, .mixedCardio,
                     .highIntensityIntervalTraining, .elliptical, .stairClimbing: kind = .conditioning
                default: return nil
                }
                return ImportedActivity(
                    id: workout.uuid,
                    activityKind: kind,
                    startedAt: workout.startDate,
                    durationMinutes: Int((workout.duration / 60).rounded()),
                    source: .appleHealth,
                    hasSetDetail: false,
                    isSpindleOwned: workout.sourceRevision.source
                        .bundleIdentifier == spindleBundleIdentifier
                )
            }
        }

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
            return try await descriptor.result(for: store).compactMap { workout in
                if
                    workout.sourceRevision.source == .default(),
                    (workout.metadata?[HKMetadataKeySyncIdentifier] as? String)?
                        .hasPrefix("workout:") == true
                {
                    return nil
                }
                return WorkoutSession(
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
