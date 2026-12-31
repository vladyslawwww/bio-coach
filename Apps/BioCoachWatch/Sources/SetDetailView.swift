import BioCoachDomain
import BioCoachSync
import SwiftUI

/// What most sets never need, one level down.
struct SetDetailView: View {
    @Bindable var model: WatchLoggerModel

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Picker("Technique", selection: $model.form.technique) {
                    ForEach(SetTechnique.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .accessibilityIdentifier("biocoach.watch.technique")

                RatingRow(
                    title: "Muscle feel",
                    value: model.form.mindMuscleConnection,
                    identifier: "biocoach.watch.mmc"
                ) {
                    model.form.setMindMuscleConnection($0)
                }
                RatingRow(
                    title: "Tension",
                    value: model.form.perceivedTension,
                    identifier: "biocoach.watch.tension"
                ) {
                    model.form.setPerceivedTension($0)
                }
            }
        }
        .navigationTitle("Technique and feel")
    }
}

private struct RatingRow: View {
    let title: String
    let value: Int
    let identifier: String
    let onSelect: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(title) \(value)/5").font(.footnote)
            HStack(spacing: 2) {
                ForEach(1 ... 5, id: \.self) { rating in
                    Button("\(rating)") { onSelect(rating) }
                        .buttonStyle(.bordered)
                        .tint(rating == value ? SpindleColor.ink : SpindleColor.inkMuted)
                        .frame(minHeight: 36)
                        .accessibilityIdentifier("\(identifier).\(rating)")
                }
            }
        }
    }
}
