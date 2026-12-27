import BioCoachSync
import SwiftUI

struct HealthSourceConnectButton: View {
    let source: HealthSource
    let store: HealthStore

    var body: some View {
        if store.isConnected(source) {
            disconnectButton
        } else {
            reconnectButton
        }
    }

    @ViewBuilder
    private var disconnectButton: some View {
        if source == .appleHealth {
            Button("Disconnect Apple Health") { Task { await store.disconnect(source) } }
                .accessibilityIdentifier("biocoach.health.disconnect.appleHealth")
        } else {
            Button("Disconnect Fitatu") { Task { await store.disconnect(source) } }
                .accessibilityIdentifier("biocoach.health.disconnect.fitatu")
        }
    }

    @ViewBuilder
    private var reconnectButton: some View {
        if source == .appleHealth {
            Button("Reconnect Apple Health") { Task { await reconnect() } }
                .accessibilityIdentifier("biocoach.health.reconnect.appleHealth")
        } else {
            Button("Reconnect Fitatu") { Task { await reconnect() } }
                .accessibilityIdentifier("biocoach.health.reconnect.fitatu")
        }
    }

    private func reconnect() async {
        do {
            try await store.reconnect(source)
        } catch {
            store.bannerMessage = "Couldn’t reconnect \(source.displayName). Try again."
        }
    }
}
