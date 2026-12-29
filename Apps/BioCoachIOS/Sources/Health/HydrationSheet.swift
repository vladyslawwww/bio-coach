import BioCoachDomain
import SwiftUI

/// Bottle-goal hydration sheet with beverage hydration factors and swipe-to-delete logs.
struct HydrationSheet: View {
    @Bindable var wellness: WellnessRoutineStore
    @Environment(\.dismiss) private var dismiss

    @State var selectedBeverage: BeverageKind = .water
    @State private var bottleSizeMl: Int = 750
    @State private var dailyBottles: Int = 2
    @State var customAmountText = ""
    @State private var showGoalEditor = false

    private let bottlePresets = [500, 750, 1000, 1200]
    let vesselPresets = [150, 250, 350, 500, 750]

    var body: some View {
        NavigationStack {
            List {
                progressSection
                if showGoalEditor {
                    goalConfigSection
                }
                beverageLogSection
                todayLogsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Hydration")
            .navigationBarTitleDisplayMode(.inline)
            .bioKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(showGoalEditor ? "Hide Goal" : "Bottle Goal") {
                        showGoalEditor.toggle()
                    }
                    .font(.subheadline.weight(.medium))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                bottleSizeMl = wellness.todayBottleSizeMl
                dailyBottles = wellness.todayBottleGoal
            }
        }
    }

    private var progressSection: some View {
        let effective = wellness.todayEffectiveWaterMl()
        let goal = wellness.todayWaterGoalMl
        let ratio = min(Double(effective) / Double(max(goal, 1)), 1.0)
        let bottlesDone = wellness.todayBottlesCompleted()

        return Section {
            VStack(alignment: .leading, spacing: BioSpacing.sm) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(format: "%.1f / %d bottles", bottlesDone, wellness.todayBottleGoal))
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .monospacedDigit()
                        Text("\(effective) / \(goal) mL net · \(wellness.todayBottleSizeMl) mL bottle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int((ratio * 100).rounded()))%")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(BioColor.longevity)
                }
                ProgressView(value: ratio)
                    .tint(BioColor.longevity)
                Button {
                    Task { _ = await wellness.logOneBottle() }
                } label: {
                    Label("Log +1 Bottle (\(wellness.todayBottleSizeMl) mL)", systemImage: "drop.fill")
                }
                .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.longevity))
            }
            .padding(.vertical, 4)
        }
    }

    private var goalConfigSection: some View {
        Section("My Bottle & Daily Goal") {
            Picker("Bottle Size", selection: $bottleSizeMl) {
                ForEach(bottlePresets, id: \.self) { size in
                    Text("\(size) mL").tag(size)
                }
            }
            .pickerStyle(.segmented)

            Stepper(
                "Daily Goal: \(dailyBottles) bottle\(dailyBottles == 1 ? "" : "s")",
                value: $dailyBottles,
                in: 1 ... 10
            )

            HStack {
                Text("Target alongside other fluids")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(bottleSizeMl * dailyBottles) mL")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            Button("Save Bottle Goal") {
                Task {
                    _ = await wellness.configureWaterGoal(bottleMl: bottleSizeMl, dailyBottles: dailyBottles)
                    showGoalEditor = false
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BioColor.longevity)
        }
    }
}
