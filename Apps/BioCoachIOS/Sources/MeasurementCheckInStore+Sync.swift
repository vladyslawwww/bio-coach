import BioCoachDomain
import BioCoachSync
import Foundation

extension MeasurementCheckInStore {
    func syncWeighIns(
        from source: any HealthDataSourceProtocol,
        through now: Date,
        canImport: @MainActor () -> Bool = { true }
    ) async {
        do {
            let samples = try await source.fetchBodyMass(from: .distantPast, to: now)
            try Task.checkCancellation()
            guard canImport() else { return }
            if try await repository.importBodyMass(samples) {
                await refresh()
            }
        } catch is CancellationError {
            return
        } catch {
            status = "Could not sync weigh-ins from Apple Health."
        }
    }

    func saveSchedule(weekdays: Set<Int>, minuteOfDay: Int) async {
        do {
            try await repository.saveSchedule(MeasurementCheckInSchedule(
                weekdays: weekdays,
                minuteOfDay: minuteOfDay
            ))
            await refresh()
            status = "Check-in schedule saved."
        } catch {
            status = "Choose at least one day and a valid time."
        }
    }

    func latestAppleHealthWeight(near date: Date) async -> BodyMassSample? {
        guard let healthSource else { status = "Apple Health is unavailable."; return nil }
        do {
            let dayStart = Calendar.current.startOfDay(for: date)
            let samples = try await healthSource.fetchBodyMass(from: dayStart, to: date)
            return samples.max { $0.recordedAt < $1.recordedAt }
        } catch {
            status = "Could not read weigh-ins from Apple Health."
            return nil
        }
    }
}
