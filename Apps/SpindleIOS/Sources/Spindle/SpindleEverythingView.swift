import SwiftUI

/// Every feature by name, so nothing depends on remembering where it lives.
struct SpindleEverythingView: View {
    let navigator: SpindleNavigator
    @State private var query = ""

    private struct Entry: Identifiable {
        let title: String
        let detail: String
        let action: @MainActor (SpindleNavigator) -> Void
        var id: String {
            title
        }
    }

    private struct Group: Identifiable {
        let title: String
        let entries: [Entry]
        var id: String {
            title
        }
    }

    var body: some View {
        SpindleList {
            ForEach(matches) { group in
                Section(group.title) {
                    ForEach(group.entries) { entry in
                        Button { entry.action(navigator) } label: { label(for: entry) }
                    }
                }
            }
        }
        .overlay {
            if matches.isEmpty {
                ContentUnavailableView {
                    Text("Nothing called \"\(query)\"").font(SpindleType.display(.title2))
                } description: {
                    Text("Clew can still find or change it.")
                } actions: {
                    Button("Ask Clew") { navigator.ask(query) }
                        .buttonStyle(SpindleSecondaryButtonStyle())
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle("Everything")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier(AccessibilityID.everythingList)
    }

    private func label(for entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.title).font(.body.weight(.semibold)).foregroundStyle(SpindlePalette.ink)
            Text(entry.detail).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
        }
        .padding(.vertical, 2)
    }

    private var matches: [Group] {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return Self.groups }
        return Self.groups.compactMap { group in
            let entries = group.entries.filter {
                "\(group.title) \($0.title) \($0.detail)".localizedStandardContains(words)
            }
            return entries.isEmpty ? nil : Group(title: group.title, entries: entries)
        }
    }

    private static let groups = [
        Group(title: "Log", entries: [
            Entry(title: "Training", detail: "Sets, rest timer and past workouts") { $0.open(.training) },
            Entry(title: "Food", detail: "Scan, weigh or cook, with every nutrient") { $0.present(.food) },
            Entry(title: "Water", detail: "Bottles and other drinks") { $0.present(.water) },
            Entry(title: "Coffee", detail: "Caffeine and your cutoff") { $0.present(.caffeine) },
            Entry(title: "Supplements", detail: "Your stack and what is due") { $0.present(.supplements) },
            Entry(title: "Body", detail: "Weight, measurements and photos") { $0.present(.body) },
            Entry(title: "Check-in", detail: "Mood, energy and stress") { $0.present(.checkIn) },
            Entry(title: "Alcohol or medication", detail: "Drinks and doses") { $0.present(.lifestyle) },
        ]),
        Group(title: "Look back", entries: [
            Entry(title: "Numbers", detail: "Sleep, steps, heart and other readings") { $0.open(.numbers) },
            Entry(title: "Past days", detail: "What you logged, day by day") { $0.open(.pastDays) },
            Entry(title: "Analytics", detail: "Charts, 3D history and muscles") {
                $0.present(.analytics(.training))
            },
            Entry(title: "Milestones", detail: "What is next, your pace, and what you reached") {
                $0.open(.milestones)
            },
            Entry(title: "Recaps", detail: "Your week, month, quarter, year and milestones") {
                $0.open(.recaps)
            },
        ]),
        Group(title: "Plan", entries: [
            Entry(title: "Goals", detail: "The result you want, and a goal for each pillar") {
                $0.open(.goals)
            },
            Entry(title: "Suggestions", detail: "What fits your goals and habits, and what you tried") {
                $0.open(.suggestions)
            },
            Entry(title: "Daily list", detail: "What each day asks for, and when") { $0.present(.routine) },
            Entry(title: "Workout routines", detail: "Saved sessions to start from") {
                $0.present(.routines)
            },
            Entry(title: "Gyms", detail: "Machines and equipment you have") { $0.present(.gyms) },
            Entry(title: "Setup", detail: "Goals, schedule, health and Clew") { $0.openSetup() },
        ]),
        Group(title: "Clew and app", entries: [
            Entry(title: "Clew", detail: "Ask about or change anything") { $0.open(.clew) },
            Entry(title: "Clew settings", detail: "Provider key, voice and memory") {
                $0.present(.clewSettings)
            },
            Entry(title: "Settings", detail: "Appearance, Apple Health, calendar, backup") {
                $0.present(.settings)
            },
        ]),
    ]
}
