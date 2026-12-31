import SwiftUI

/// Mood, energy, stress and optional tags in one short sheet.
struct SpindleCheckInSheet: View {
    @Bindable var health: HealthStore
    let onSaved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mood = 3
    @State private var energy = 3
    @State private var stress = 3
    @State private var tags: Set<String> = []
    @State private var error: String?

    private static let tagOptions = ["Great Sleep", "High Focus", "Sore", "Wired", "Travel", "Sick"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                    rating("Mood", low: "Drained", high: "Bright", value: $mood)
                    rating("Energy", low: "Empty", high: "Charged", value: $energy)
                    rating("Stress", low: "Calm", high: "High", value: $stress)
                    tagPicker
                    if let error {
                        SpindleStatusBanner(message: error, systemImage: "exclamationmark.triangle")
                    }
                    Button("Save check-in", action: save).buttonStyle(SpindlePrimaryButtonStyle())
                }
                .padding(SpindleSpacing.lg)
            }
            .spindleCanvasBackground()
            .foregroundStyle(SpindlePalette.ink)
            .navigationTitle("Check in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear(perform: restore)
        }
    }

    private func rating(_ title: String, low: String, high: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            Text(title).font(SpindleType.display(.title3)).accessibilityHidden(true)
            HStack(spacing: SpindleSpacing.xs) {
                ForEach(1 ... 5, id: \.self) { level in
                    let isSelected = value.wrappedValue == level
                    Button { value.wrappedValue = level } label: {
                        Text("\(level)").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SpindleSecondaryButtonStyle(isSelected: isSelected))
                    .accessibilityLabel("\(title) \(level) of 5")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            HStack {
                Text(low)
                Spacer()
                Text(high)
            }
            .font(.footnote)
            .foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private var tagPicker: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text("Anything else?").font(SpindleType.display(.title3))
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 128), alignment: .leading)],
                alignment: .leading
            ) {
                ForEach(Self.tagOptions, id: \.self) { tag in
                    let isSelected = tags.contains(tag)
                    Button(tag) { tags.formSymmetricDifference([tag]) }
                        .buttonStyle(SpindleSecondaryButtonStyle(isSelected: isSelected))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func restore() {
        guard let saved = health.todaySnapshot?.mood else { return }
        mood = saved.moodScore
        energy = saved.energyScore
        stress = saved.stressScore
        tags = Set(saved.tags)
    }

    private func save() {
        health.draft.mood = mood
        health.draft.energy = energy
        health.draft.stress = stress
        health.draft.tags = tags.sorted()
        Task {
            if await health.saveCheckIn() {
                onSaved("Check-in saved.")
                dismiss()
            } else {
                error = "That did not save. Try again."
            }
        }
    }
}
