#if canImport(HealthKit)
    public import BioCoachDomain
    public import Foundation
    import HealthKit

    public extension AppleHealthKitDataSource {
        func fetchSnapshots(
            from startDate: Date,
            to endDate: Date
        ) async throws -> [DailyHealthSnapshot] {
            guard backend.isHealthDataAvailable else {
                return []
            }

            var currentDayStart = calendar.startOfDay(for: startDate)
            let lastDayStart = calendar.startOfDay(for: endDate)
            var snapshots: [DailyHealthSnapshot] = []

            while currentDayStart <= lastDayStart {
                guard let nextDayStart = calendar.date(byAdding: .day, value: 1, to: currentDayStart) else {
                    break
                }
                let dayId = DailyHealthSnapshot.dayIdentifier(for: currentDayStart, calendar: calendar)
                if let snapshot = await queryDay(
                    dayId: dayId,
                    dayStart: currentDayStart,
                    dayEnd: nextDayStart
                ) {
                    snapshots.append(snapshot)
                }
                currentDayStart = nextDayStart
            }

            return snapshots
        }

        func fetchBodyMass(from startDate: Date, to endDate: Date) async throws -> [BodyMassSample] {
            guard backend.isHealthDataAvailable else { return [] }
            return try await backend.queryBodyMass(start: startDate, end: endDate)
        }

        func deleteBioCoachWorkout(id: UUID) async throws -> Bool {
            guard let sourceBundleIdentifier = Bundle.main.bundleIdentifier else {
                throw HealthSyncError.queryFailed("Could not identify the Bio-Coach HealthKit source.")
            }
            return try await backend.deleteBioCoachWorkout(
                id: id,
                sourceBundleIdentifier: sourceBundleIdentifier
            )
        }

        private func queryDay(
            dayId: String,
            dayStart: Date,
            dayEnd: Date
        ) async -> DailyHealthSnapshot? {
            async let daySteps = safeOptional {
                try await backend.queryStepCount(start: dayStart, end: dayEnd)
            }
            async let dayEnergy = safeOptional {
                try await backend.queryActiveEnergy(start: dayStart, end: dayEnd)
            }
            async let sleepSamples = safeSleepSamples(wakeDayStart: dayStart)
            async let dayHeart = backend.queryHeartMetrics(start: dayStart, end: dayEnd)
            async let nutritionSamples = backend.queryNutritionSamples(start: dayStart, end: dayEnd)
            async let dayWorkouts = strengthSessions(start: dayStart, end: dayEnd)
            async let dayActivities = importedActivities(start: dayStart, end: dayEnd)

            let (steps, energy, heart, workouts, importedActivities) = await (
                daySteps, dayEnergy, dayHeart, dayWorkouts, dayActivities
            )
            let sleep = await HealthKitSleepQuery.computeSleepRecord(
                from: sleepSamples,
                wakeDayStart: dayStart,
                calendar: calendar
            )
            let nutrition = await HealthKitNutritionQuery.selectPreferredNutrition(from: nutritionSamples)
            let hasAnyMetric = steps != nil || energy != nil || sleep != nil || heart != nil || nutrition !=
                nil
            guard hasAnyMetric || !workouts.isEmpty || !importedActivities.isEmpty else {
                return nil
            }

            return DailyHealthSnapshot(
                id: dayId,
                day: dayStart,
                steps: steps.map { Int($0.rounded()) } ?? 0,
                activeEnergyKcal: energy.map { Int($0.rounded()) } ?? 0,
                sleep: sleep,
                nutrition: nutrition,
                mood: nil,
                workouts: workouts,
                importedActivities: importedActivities,
                heart: heart,
                hasMeasuredSteps: steps != nil,
                hasMeasuredActiveEnergy: energy != nil
            )
        }

        private func strengthSessions(start: Date, end: Date) async -> [WorkoutSession] {
            do {
                return try await backend.strengthSessions(start: start, end: end)
            } catch {
                return []
            }
        }

        private func importedActivities(start: Date, end: Date) async -> [ImportedActivity] {
            do {
                return try await backend.importedActivities(start: start, end: end)
            } catch {
                return []
            }
        }

        private func safeOptional(_ query: () async throws -> Double?) async -> Double? {
            do {
                return try await query()
            } catch {
                return nil
            }
        }

        private func safeSleepSamples(wakeDayStart: Date) async -> [SleepSampleInterval] {
            do {
                return try await backend.querySleepSamples(wakeDayStart: wakeDayStart, calendar: calendar)
            } catch {
                return []
            }
        }
    }
#endif
