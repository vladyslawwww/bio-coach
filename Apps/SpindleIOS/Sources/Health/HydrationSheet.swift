import SpindleDomain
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
            SpindleList {
                progressSection
                if showGoalEditor {
                    goalConfigSection
                }
                beverageLogSection
                todayLogsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Water")
            .navigationBarTitleDisplayMode(.inline)
            .spindleKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(showGoalEditor ? "Hide goal" : "Goal") {
                        showGoalEditor.toggle()
                    }
                    .font(.subheadline.weight(.medium))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                bottleSizeMl = wellness.snapshot.waterRoutine.bottleAmountMillilitres
                dailyBottles = wellness.snapshot.waterRoutine.dailyBottleGoal
            }
        }
    }

    private var progressSection: some View {
        let effective = wellness.effectiveWaterMl()
        let goal = wellness.snapshot.waterRoutine.dailyGoalMillilitres
        let ratio = min(Double(effective) / Double(max(goal, 1)), 1.0)
        let bottles = wellness.bottlesCompleted()
            .formatted(.number.precision(.fractionLength(0 ... 1)))

        return Section {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            "\(bottles) of \(wellness.snapshot.waterRoutine.dailyBottleGoal) bottles"
                        )
                        .font(SpindleType.display(.title2))
                        .monospacedDigit()
                        Text("\(effective) of \(goal) mL")
                            .font(.footnote)
                            .foregroundStyle(SpindlePalette.inkMuted)
                    }
                    Spacer()
                    Text("\(Int((ratio * 100).rounded()))%")
                        .font(SpindleType.display(.headline))
                        .foregroundStyle(SpindlePalette.ink)
                }
                ProgressView(value: ratio)
                    .tint(SpindlePalette.ink)
                Button {
                    Task { _ = await wellness.logOneBottle() }
                } label: {
                    Text("Log one bottle, \(wellness.snapshot.waterRoutine.bottleAmountMillilitres) mL")
                }
                .buttonStyle(SpindlePrimaryButtonStyle())
            }
            .padding(.vertical, 4)
        }
    }

    private var goalConfigSection: some View {
        Section("My bottle and daily goal") {
            Picker("Bottle size", selection: $bottleSizeMl) {
                ForEach(bottlePresets, id: \.self) { size in
                    Text("\(size) mL").tag(size)
                }
            }
            .pickerStyle(.segmented)

            Stepper(
                "Daily goal: \(dailyBottles) bottle\(dailyBottles == 1 ? "" : "s")",
                value: $dailyBottles,
                in: 1 ... 10
            )

            HStack {
                Text("Target alongside other fluids")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
                Spacer()
                Text("\(bottleSizeMl * dailyBottles) mL")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            Button("Save bottle goal") {
                Task {
                    _ = await wellness.configureWaterGoal(bottleMl: bottleSizeMl, dailyBottles: dailyBottles)
                    showGoalEditor = false
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(SpindlePalette.ink)
        }
    }
}
