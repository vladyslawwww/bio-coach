import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

extension MeasurementCheckInStore {
    func refresh() async {
        do {
            snapshot = try await repository.snapshot()
            for photoID in snapshot.checkIns.flatMap(\.progressPhotoIDs) {
                do {
                    let data = try await photoStore.load(photoID)
                    if let image = UIImage(data: data) {
                        photoImages[photoID] = image
                    }
                } catch {
                    status = "A saved photo could not be opened."
                }
            }
        } catch {
            status = "Could not load measurement check-ins."
        }
    }

    func syncWeighIns(from source: any HealthDataSourceProtocol, through now: Date) async {
        do {
            let samples = try await source.fetchBodyMass(from: .distantPast, to: now)
            try Task.checkCancellation()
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
            let samples = try await healthSource.fetchBodyMass(
                from: dayStart,
                to: date
            )
            return samples.max { $0.recordedAt < $1.recordedAt }
        } catch {
            status = "Could not read weigh-ins from Apple Health."
            return nil
        }
    }
}
