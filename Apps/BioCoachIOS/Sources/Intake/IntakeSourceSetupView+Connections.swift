import BioCoachSync
import SwiftUI

extension IntakeSourceSetupView {
    func connectAppleHealth() async {
        isConnectingAppleHealth = true
        defer { isConnectingAppleHealth = false }
        do {
            try await healthStore.reconnect(.appleHealth)
        } catch {
            healthStore.bannerMessage = "Couldn’t request Apple Health access. "
                + "You can retry or continue manually."
        }
    }

    func connectFitatu() async {
        isConnectingFitatu = true
        defer { isConnectingFitatu = false }
        do {
            try await healthStore.reconnect(.fitatu)
        } catch {
            healthStore.bannerMessage = "Couldn’t refresh Fitatu data. "
                + "You can retry or continue manually."
        }
    }
}
