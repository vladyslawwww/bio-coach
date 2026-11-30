#if canImport(HealthKit)
    public import BioCoachDomain
    public import Foundation
    public import HealthKit

    /// Production Apple HealthKit data source querying steps, energy, sleep, heart metrics, and Fitatu
    /// nutrition.
    public actor AppleHealthKitDataSource: HealthDataSourceProtocol, HealthWorkoutDeletionSourceProtocol {
        public let sourceKind: DataSourceKind = .appleHealth
        private let backend: any HealthKitBackendProtocol
        private let calendar: Calendar

        static var readTypes: Set<HKObjectType> {
            [
                HKObjectType.workoutType(),
                HKQuantityType(.stepCount),
                HKQuantityType(.activeEnergyBurned),
                HKCategoryType(.sleepAnalysis),
                HKQuantityType(.restingHeartRate),
                HKQuantityType(.heartRateVariabilitySDNN),
                HKQuantityType(.bodyMass),
                HKQuantityType(.dietaryEnergyConsumed),
                HKQuantityType(.dietaryProtein),
                HKQuantityType(.dietaryCarbohydrates),
                HKQuantityType(.dietaryFatTotal),
            ]
        }

        public init(healthStore: HKHealthStore? = nil, calendar: Calendar = .current) {
            backend = LiveHealthKitBackend(healthStore: healthStore)
            self.calendar = calendar
        }

        init(backend: any HealthKitBackendProtocol, calendar: Calendar = .current) {
            self.backend = backend
            self.calendar = calendar
        }

        public func authorizationStatus() async -> HealthAuthorizationStatus {
            guard backend.isHealthDataAvailable else {
                return .notAvailable
            }
            do {
                let status = try await backend.authorizationRequestStatus(readTypes: Self.readTypes)
                switch status {
                case .unnecessary:
                    return .requestCompleted
                case .shouldRequest, .unknown:
                    return .notDetermined
                @unknown default:
                    return .notDetermined
                }
            } catch {
                return .notDetermined
            }
        }

        public func requestAuthorization() async throws -> HealthAuthorizationStatus {
            guard backend.isHealthDataAvailable else {
                return .notAvailable
            }
            try await backend.requestAuthorization(readTypes: Self.readTypes)
            return await authorizationStatus()
        }

        public func fetchSnapshots(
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

        public func fetchBodyMass(from startDate: Date, to endDate: Date) async throws -> [BodyMassSample] {
            guard backend.isHealthDataAvailable else { return [] }
            return try await backend.queryBodyMass(start: startDate, end: endDate)
        }

        public func deleteBioCoachWorkout(id: UUID) async throws -> Bool {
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
            let steps = await safeOptional { try await backend.queryStepCount(start: dayStart, end: dayEnd) }
            let energy = await safeOptional {
                try await backend.queryActiveEnergy(start: dayStart, end: dayEnd)
            }
            let sleepSamples = await safeSleepSamples(wakeDayStart: dayStart)
            let sleep = HealthKitSleepQuery.computeSleepRecord(
                from: sleepSamples,
                wakeDayStart: dayStart,
                calendar: calendar
            )
            let heart = await backend.queryHeartMetrics(start: dayStart, end: dayEnd)
            let nutritionSamples = await backend.queryNutritionSamples(start: dayStart, end: dayEnd)
            let nutrition = HealthKitNutritionQuery.selectPreferredNutrition(from: nutritionSamples)

            let hasAnyMetric = steps != nil || energy != nil || sleep != nil || heart != nil || nutrition !=
                nil
            let workouts = await strengthSessions(start: dayStart, end: dayEnd)
            let importedActivities = await importedActivities(start: dayStart, end: dayEnd)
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
