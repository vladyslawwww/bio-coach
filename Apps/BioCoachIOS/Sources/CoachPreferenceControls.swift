import BioCoachPersistence
import SwiftUI

struct CoachPreferenceControls: View {
    let repository: CoachPreferenceRepository
    @State var snapshot = CoachPreferenceSnapshot()
    @State var draftMinute = 540
    @State var statusMessage: String?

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

    static func date(for minute: Int) -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        components.hour = minute / 60
        components.minute = minute % 60
        return Calendar.current.date(from: components) ?? .now
    }

    static func minute(from date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }
}
