import BioCoachDomain
import SwiftUI

extension IntakeGateView {
    var hasMissingSources: Bool {
        guard let healthStore else { return false }
        return !healthStore.authStatus.canQueryHealthData
            || !healthStore.isConnected(.appleHealth)
            || !healthStore.isConnected(.fitatu)
    }

    func missingInsightsMessage(for healthStore: HealthStore) -> String {
        var unavailable: [String] = []
        if !healthStore.authStatus.canQueryHealthData || !healthStore.isConnected(.appleHealth) {
            unavailable.append("steps, activity, sleep, and heart")
        }
        if !healthStore.isConnected(.fitatu) {
            unavailable.append("Fitatu nutrition")
        }
        let insights = unavailable.joined(separator: " and ")
        return "Unavailable until connected: \(insights). "
            + "Manual answers and core tracking still work; connect sources later in Health."
    }
}
