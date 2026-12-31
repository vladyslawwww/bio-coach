import BioCoachDomain
import SwiftUI

struct CoachTrainingDefaults: View {
    @ObservedObject var store: CoachHarnessStore
    let focus: FocusState<Bool>.Binding
    @State private var rir = 2
    @State private var minimum = 8
    @State private var maximum = 12
    @State private var rest = 90
    @State private var notes = ""
    @State private var pending: Task<Void, Never>?

    var body: some View {
        Section("Training defaults") {
            Stepper(rir == 0 ? "RIR 0 (Failure)" : "RIR \(rir)", value: $rir, in: 0 ... 5)
            Stepper("Min reps · \(minimum)", value: $minimum, in: 1 ... maximum)
            Stepper("Max reps · \(maximum)", value: $maximum, in: minimum ... 50)
            Stepper("Rest · \(rest)s", value: $rest, in: 15 ... 600, step: 15)
            TextField("Style notes (optional)", text: $notes, axis: .vertical)
                .focused(focus).lineLimit(1 ... 4)
        }
        .onChange(of: draft) { _, value in
            let previous = pending
            pending = Task {
                await previous?.value
                await store.saveTrainingStyle(value.preferences(categories: store.trainingStyle.categories))
            }
        }
    }

    init(store: CoachHarnessStore, focus: FocusState<Bool>.Binding) {
        self.store = store
        self.focus = focus
        let style = store.trainingStyle
        _rir = State(initialValue: style.preferredRIR)
        _minimum = State(initialValue: style.repRangeMin)
        _maximum = State(initialValue: style.repRangeMax)
        _rest = State(initialValue: style.defaultRestSeconds)
        _notes = State(initialValue: style.notes ?? "")
    }

    private var draft: Draft {
        Draft(rir: rir, minimum: minimum, maximum: maximum, rest: rest, notes: notes)
    }

    private struct Draft: Equatable {
        let rir: Int
        let minimum: Int
        let maximum: Int
        let rest: Int
        let notes: String

        func preferences(
            categories: [TrainingStylePreferences.Category: TrainingStylePreferences.Prescription]?
        ) -> TrainingStylePreferences {
            TrainingStylePreferences(
                preferredRIR: rir,
                repRangeMin: minimum,
                repRangeMax: maximum,
                defaultRestSeconds: rest,
                notes: notes,
                updatedAt: Date(),
                categories: categories
            )
        }
    }
}
