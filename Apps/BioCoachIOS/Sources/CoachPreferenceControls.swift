import BioCoachPersistence
import SwiftUI

struct CoachPreferenceControls: View {
    let repository: CoachPreferenceRepository
    @State private var snapshot = CoachPreferenceSnapshot()
    @State private var draftMinute = 540
    @State private var statusMessage: String?

    var body: some View {
        Group {
            if let minute = snapshot.preferredMinuteOfDay {
                LabeledContent(
                    snapshot.isProvisional ? "Provisional preference" : "Saved preference",
                    value: label(minute)
                )
                .accessibilityIdentifier("biocoach.preference.savedValue")
                Text(snapshot.isProvisional
                    ? "Inferred from repeated plan choices. It only ranks times inside your available window."
                    : "Used to rank future plan times inside the available window.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("biocoach.preference.explanation")
            } else {
                Text("No preferred time saved yet. Repeated saved plan times can suggest one.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("biocoach.preference.explanation")
            }
            if snapshot.isProvisional {
                Button("Use this preference") { Task { await confirmInference() } }
                    .accessibilityIdentifier("biocoach.preference.confirm")
            }
            DatePicker("Preferred time", selection: dateBinding, displayedComponents: [.hourAndMinute])
                .accessibilityIdentifier("biocoach.preference.editor")
            Button("Save preference") { Task { await saveCorrection() } }
                .accessibilityIdentifier("biocoach.preference.save")
            if let undo = snapshot.correctionUndo {
                Button("Undo saved preference") { Task { await undoCorrection(undo) } }
                    .accessibilityIdentifier("biocoach.preference.undo")
            }
            if let statusMessage {
                Text(statusMessage).font(.footnote).accessibilityIdentifier("biocoach.preference.status")
            }
        }
        .task { await refresh() }
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: { Self.date(for: draftMinute) },
            set: { draftMinute = Self.minute(from: $0) }
        )
    }

    private func refresh() async {
        do {
            snapshot = try await repository.fetch()
            if let value = snapshot.preferredMinuteOfDay {
                draftMinute = value
            }
        } catch {
            statusMessage = "Could not load the saved preference."
        }
    }

    private func confirmInference() async {
        do {
            snapshot = try await repository.confirmInference()
            statusMessage = "Saved \(label(snapshot.preferredMinuteOfDay ?? draftMinute))."
        } catch {
            statusMessage = "Could not save this preference."
        }
    }

    private func saveCorrection() async {
        do {
            guard try await repository.correct(minuteOfDay: draftMinute) != nil else { return }
            await refresh()
            statusMessage = "Saved \(label(draftMinute))."
        } catch {
            statusMessage = "Could not save this preference."
        }
    }

    private func undoCorrection(_ change: CoachPreferenceUndo) async {
        do {
            let didUndo = try await repository.undo(change)
            await refresh()
            statusMessage = didUndo ? "Preference undo saved." : "A newer edit was kept."
        } catch {
            statusMessage = "Could not undo this preference."
        }
    }

    private func label(_ minute: Int) -> String {
        let hour = minute / 60
        let remainder = minute % 60
        return String(format: "%02d:%02d", hour, remainder)
    }

    private static func date(for minute: Int) -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        components.hour = minute / 60
        components.minute = minute % 60
        return Calendar.current.date(from: components) ?? .now
    }

    private static func minute(from date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }
}
