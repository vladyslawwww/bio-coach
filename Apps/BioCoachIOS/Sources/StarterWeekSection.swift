import BioCoachPersistence
import SwiftUI

struct StarterWeekSection: View {
    let week: StarterWeek
    var showsAllSessions = false
    let onOpenWorkout: () -> Void

    var body: some View {
        if showsAllSessions {
            Section("Starter week") {
                Label("Saved starter week", systemImage: "sparkles")
                    .font(.headline)
                    .accessibilityIdentifier(AccessibilityID.starterWeekLabel)
                Text("Built from your saved intake answers. This starter plan is available offline.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(week.sessions) { session in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.dayLabel)
                            .font(.headline)
                        Text(session.focus)
                            .font(.subheadline)
                        Text(
                            "\(session.exerciseName) · \(session.target.sets) sets of \(session.target.reps)"
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier(AccessibilityID.starterWeekSession)
                }
                if let next = week.nextSession {
                    Button("Open next workout: \(next.exerciseName)", action: onOpenWorkout)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier(AccessibilityID.starterWeekStart)
                }
            }
        } else if let next = week.nextSession {
            VStack(alignment: .leading, spacing: 10) {
                Label("Saved starter week", systemImage: "sparkles")
                    .font(.headline)
                    .accessibilityIdentifier(AccessibilityID.starterWeekLabel)
                Text("Next action · \(next.dayLabel)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(next.exerciseName)
                    .font(.title3.bold())
                Text("\(next.target.sets) sets of \(next.target.reps) reps · based on your intake answers")
                    .foregroundStyle(.secondary)
                Button("Open next workout") {
                    onOpenWorkout()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.starterWeekStart)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
