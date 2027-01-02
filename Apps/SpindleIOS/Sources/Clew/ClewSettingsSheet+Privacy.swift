import SwiftUI

extension ClewSettingsSheet {
    @ViewBuilder
    var clewPrivacyAndNotifications: some View {
        Section {
            Button("Enable check-in reminders") { Task { await allowNotifications() } }
            Toggle("Notify me about check-ins and patterns", isOn: $proactiveNotifications)
                .onChange(of: proactiveNotifications) { _, isOn in
                    guard isOn else { return }
                    Task { proactiveNotifications = await allowNotifications() }
                }
            Toggle("Proactive check-in on open", isOn: Binding(
                get: { store.proactiveAutoCheckIn },
                set: { store.setProactiveAutoCheckIn($0) }
            ))
        }
        Section {
            Toggle("Allow public web research", isOn: $publicResearch)
        } footer: {
            Text(
                "Clew can send public search terms to wikipedia, europe PMC, Exa, and Google "
                    + "without asking each time. Each query appears in chat."
            )
        }
        Section {
            Toggle("Share calendar event titles", isOn: $sharesCalendarTitles)
            Toggle("Share detailed Apple Health records", isOn: $sharesRawHealth)
            Toggle("Share saved progress photos", isOn: $sharesProgressPhotos)
        } footer: {
            Text("Clew can send these to your configured AI provider when needed for a request.")
        }
    }

    /// Asks once. After a refusal only iOS Settings can change it, so this says where.
    @discardableResult
    private func allowNotifications() async -> Bool {
        do {
            if try await ClewFollowUp.enableNotifications() {
                return true
            }
            store.errorMessage = "Enable notifications for Spindle in iOS Settings."
        } catch {
            store.errorMessage = "Could not enable notifications."
        }
        return false
    }
}
