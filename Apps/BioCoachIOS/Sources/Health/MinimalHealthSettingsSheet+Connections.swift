import BioCoachSync
import SwiftUI

extension MinimalHealthSettingsSheet {
    func connectAppleHealth() async {
        do {
            try await health.requestAuthorization()
            guard
                health.authStatus.canQueryHealthData,
                health.sourceConnections.shouldFetchAppleHealth else { return }
            await measurements.syncWeighIns(from: health.dataSource, through: health.now()) {
                health.sourceConnections.shouldFetchAppleHealth
            }
        } catch {
            health.bannerMessage = "Could not connect to Apple Health."
        }
    }

    func toggleWriteback() async {
        if writesLocalRecords {
            writesLocalRecords = false
            return
        }
        guard let source = health.dataSource as? AppleHealthKitDataSource else { return }
        do {
            try await source.requestWriteAuthorization()
            writesLocalRecords = true
        } catch {
            health.bannerMessage = "Could not turn on saving to Apple Health."
        }
    }

    func authorizeCoachHealth() async {
        guard let source = health.dataSource as? AppleHealthKitDataSource else { return }
        do {
            try await source.requestCoachHealthAuthorization()
        } catch {
            health.bannerMessage = "Could not request more Apple Health data for Coach."
        }
    }

    func authorizeClinicalRecords() async {
        guard let source = health.dataSource as? AppleHealthKitDataSource else { return }
        do {
            try await source.requestClinicalHealthAuthorization()
        } catch {
            health.bannerMessage = "Could not request Apple Health clinical records."
        }
    }

    @available(iOS 26.0, *)
    func authorizeMedications() async {
        guard let source = health.dataSource as? AppleHealthKitDataSource else { return }
        do {
            try await source.requestCoachMedicationAuthorization()
        } catch {
            health.bannerMessage = "Could not request Apple Health medication access."
        }
    }

    func connectCalendar() async {
        do {
            let granted = try await EventKitCalendarDataSource().requestAccess()
            calendarStatusText = granted
                ? "Apple Calendar connected."
                : "Calendar permission was denied."
        } catch {
            calendarStatusText = "Apple Calendar unavailable."
        }
    }
}
