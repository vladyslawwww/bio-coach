import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension ContentView {
    func openRecoveryAction(_ action: RecoveryReminderAction) {
        switch action.destination {
        case .dailyCheckIn:
            selectedTab = 1
            showsCheckIn = true
        case .nutritionEvidence:
            selectedTab = 1
        case .recoveryPlan:
            selectedTab = 3
        }
        Task {
            do {
                try await reminderModel.acknowledge(dayID: health.currentDayId)
            } catch {
                health.bannerMessage = "Could not update recovery reminder status."
            }
        }
    }

    func skipRecoveryAction(_ actionID: String) {
        let dayID = health.currentDayId
        Task {
            do {
                try await reminderModel.skip(actionID: actionID, dayID: dayID)
                await refreshRecoveryReminders()
            } catch {
                health.bannerMessage = "Could not skip this recovery action."
            }
        }
    }
}
