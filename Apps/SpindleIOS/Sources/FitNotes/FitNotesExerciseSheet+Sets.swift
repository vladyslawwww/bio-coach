import SpindleAnalytics
import SwiftUI

extension FitNotesExerciseSheet {
    private var workingSets: Int {
        todayEntries.count { !$0.loggedSet.isWarmup }
    }

    private var plannedSets: Int? {
        exerciseGroup?.targetSets.map { max(workingSets, $0) }
    }

    var setProgress: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
            SpindleSetProgress(done: workingSets, planned: plannedSets)
            RestPill()
        }
    }

    func lastSessionStrip(_ prior: ExerciseSessionRecord) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text("Last time, \(prior.date.formatted(.dateTime.month(.abbreviated).day()))")
                .font(SpindleType.display(.title3))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: SpindleSpacing.sm) {
                    ForEach(prior.sets) { set in
                        Button("\(formatKg(set.loadKg)) × \(set.reps)") {
                            loadKg = set.loadKg
                            reps = set.reps
                            rir = set.rir
                            isWarmup = set.isWarmup
                        }
                        .monospacedDigit()
                        .accessibilityHint("Fills in this weight and reps")
                    }
                }
            }
            .buttonStyle(SpindleSecondaryButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var inputCard: some View {
        VStack(spacing: SpindleSpacing.md) {
            weightRow
            repsRow
            optionalControlsRow
            Button(saveTitle) { Task { await saveOrUpdateSet() } }
                .buttonStyle(SpindlePrimaryButtonStyle())
                .accessibilityIdentifier(AccessibilityID.exerciseSaveSet)
            if editingEntry != nil {
                Button("Cancel edit") { editingEntry = nil }.buttonStyle(SpindleSecondaryButtonStyle())
            }
            trainingEquipmentControls
            TextField("Note, such as pause reps or belt", text: $note)
                .padding(12)
                .spindleCardChrome(radius: SpindleRadius.chip, sunken: true)
        }
        .foregroundStyle(SpindlePalette.ink)
    }

    private var saveTitle: String {
        if editingEntry != nil {
            return "Update set"
        }
        return isWarmup ? "Log warm-up" : "Log set \(workingSets + 1)"
    }

    private var weightRow: some View {
        adjuster(
            less: { loadKg = max(0, loadKg - loadStepKg) },
            more: { loadKg = min(500, loadKg + loadStepKg) },
            name: "Weight",
            value: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("0", value: $loadKg, format: .number.precision(.fractionLength(0 ... 2)))
                        .keyboardType(.decimalPad)
                        .font(SpindleType.hero)
                        .multilineTextAlignment(.trailing)
                        .fixedSize()
                        .accessibilityLabel("Weight in kilograms")
                    Button("kg") { showPlates = true }
                        .font(SpindleType.display(.title2))
                        .underline()
                        .buttonStyle(SpindleTextButtonStyle())
                        .accessibilityLabel("Plates for this weight")
                }
            }
        )
    }

    private var repsRow: some View {
        adjuster(
            less: { reps = max(1, reps - 1) },
            more: { reps = min(100, reps + 1) },
            name: "Reps",
            value: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("10", value: $reps, format: .number)
                        .keyboardType(.numberPad)
                        .font(SpindleType.hero)
                        .multilineTextAlignment(.trailing)
                        .fixedSize()
                        .accessibilityLabel("Reps")
                    Text("reps").font(SpindleType.display(.title2)).accessibilityHidden(true)
                }
            }
        )
    }

    private func adjuster(
        less: @escaping () -> Void,
        more: @escaping () -> Void,
        name: String,
        @ViewBuilder value: () -> some View
    ) -> some View {
        HStack {
            stepButton("minus", label: "\(name) down", action: less)
            Spacer(minLength: 0)
            // Already the largest text on screen, so it stops growing before it pushes the buttons off.
            value().lineLimit(1).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            Spacer(minLength: 0)
            stepButton("plus", label: "\(name) up", action: more)
        }
    }

    private func stepButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .frame(width: 60, height: 60)
                .overlay { Circle().strokeBorder(SpindlePalette.strokeSubtle, lineWidth: 1.5) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private var optionalControlsRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SpindleSpacing.sm) { optionalControls }
            VStack(spacing: SpindleSpacing.sm) { optionalControls }
        }
    }

    @ViewBuilder
    private var optionalControls: some View {
        Menu("\(rir) in reserve") {
            Picker("Reps in reserve", selection: $rir) {
                ForEach(0 ... 10, id: \.self) { Text("\($0) in reserve").tag($0) }
            }
        }
        .buttonStyle(SpindleSecondaryButtonStyle())
        Button("Warm-up") { isWarmup.toggle() }
            .buttonStyle(SpindleSecondaryButtonStyle(isSelected: isWarmup))
            .accessibilityAddTraits(isWarmup ? .isSelected : [])
        Menu("Rest \(restSeconds) s") {
            Picker("Rest", selection: $restSeconds) {
                ForEach([60, 90, 120, 180], id: \.self) { Text("\($0) seconds").tag($0) }
            }
        }
        .buttonStyle(SpindleSecondaryButtonStyle())
    }
}
