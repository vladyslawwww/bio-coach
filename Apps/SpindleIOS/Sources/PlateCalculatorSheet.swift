import SpindleDomain
import SwiftUI

/// Native barbell plate loading breakdown and low-fatigue warm-up ramp calculator.
struct PlateCalculatorSheet: View {
    let workingLoadKg: Double
    let onDone: () -> Void

    @State private var barWeightKg: Double = PlateCalculator.standardBarKg

    private var loadout: PlateLoadout {
        PlateCalculator.calculate(targetLoadKg: workingLoadKg, barWeightKg: barWeightKg)
    }

    private var warmupSets: [WarmupSetTarget] {
        PlateCalculator.warmupRamp(workingLoadKg: workingLoadKg, barWeightKg: barWeightKg)
    }

    var body: some View {
        NavigationStack {
            SpindleForm {
                barSection
                platesSection
                warmupSection
            }
            .navigationTitle("Plate calculator")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
    }

    private var barSection: some View {
        Section("Target load") {
            LabeledContent("Working load") {
                Text("\(workingLoadKg, specifier: "%.1f") kg")
                    .font(.headline)
            }
            Picker("Barbell", selection: $barWeightKg) {
                Text("20 kg olympic").tag(20.0)
                Text("15 kg women's").tag(15.0)
            }
            .pickerStyle(.segmented)
        }
    }

    private var platesSection: some View {
        Section("Load per side") {
            if loadout.platesPerSide.isEmpty {
                Text("Empty bar (\(barWeightKg, specifier: "%.0f") kg).")
                    .foregroundStyle(SpindlePalette.inkMuted)
            } else {
                ForEach(loadout.platesPerSide, id: \.weightKg) { plate in
                    LabeledContent("\(plate.weightKg, specifier: "%.2g") kg plate") {
                        Text("x\(plate.countPerSide) per side")
                            .font(.headline)
                    }
                }
            }
            if loadout.remainderKg > 0 {
                Text(remainderText)
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.ink)
            }
        }
    }

    private var remainderText: String {
        let achievable = loadout.achievableLoadKg.formatted(.number.precision(.fractionLength(0 ... 2)))
        let short = loadout.remainderKg.formatted(.number.precision(.fractionLength(0 ... 2)))
        return "Closest achievable: \(achievable) kg (short by \(short) kg)."
    }

    private var warmupSection: some View {
        Section("Low-fatigue warm-up ramp") {
            if warmupSets.isEmpty {
                Text("Working load is at bar weight. Perform 1 light groove set.")
                    .foregroundStyle(SpindlePalette.inkMuted)
            } else {
                ForEach(warmupSets, id: \.percentOfWorkingLoad) { set in
                    LabeledContent("\(set.percentOfWorkingLoad)%") {
                        Text("\(set.loadKg, specifier: "%.1f") kg x \(set.reps) reps")
                    }
                }
            }
        }
    }
}
