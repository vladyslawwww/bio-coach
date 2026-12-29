import BioCoachDomain
import SwiftUI

/// Bottle-goal hydration sheet with beverage hydration factors and swipe-to-delete logs.
struct HydrationSheet: View {
    @Bindable var wellness: WellnessRoutineStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedBeverage: BeverageKind = .water
    @State private var bottleSizeMl: Int = 750
    @State private var dailyBottles: Int = 2
    @State private var customAmountText = ""
    @State private var showGoalEditor = false

    private let bottlePresets = [500, 750, 1000, 1200]
    private let vesselPresets = [150, 250, 350, 500, 750]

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

    private var beverageLogSection: some View {
        Section("Log Other Drink") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BeverageKind.allCases) { kind in
                        let selected = selectedBeverage == kind
                        Button {
                            selectedBeverage = kind
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: kind.systemImage).font(.subheadline)
                                Text(kind.displayName).font(.caption2.weight(.semibold))
                                Text("\(kind.hydrationPercent)%").font(.caption2).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                selected ? BioColor.longevity.opacity(0.2) : BioColor.surfaceSunken,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                ForEach(vesselPresets, id: \.self) { ml in
                    Button("+\(ml)") {
                        Task { _ = await wellness.logBeverage(amountMillilitres: ml, kind: selectedBeverage) }
                    }
                    .font(.caption.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(BioColor.surfaceSunken, in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            HStack {
                TextField("Custom mL", text: $customAmountText)
                    .keyboardType(.numberPad)
                Button("Add") {
                    guard let ml = Int(customAmountText), ml > 0 else { return }
                    customAmountText = ""
                    Task { _ = await wellness.logBeverage(amountMillilitres: ml, kind: selectedBeverage) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BioColor.longevity)
            }
        }
    }

    private var todayLogsSection: some View {
        let logs = wellness.todayWaterLogs()
        return Section("Today's Drinks (\(logs.count))") {
            if logs.isEmpty {
                Text("No drinks logged yet today.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(logs) { log in
                    HStack {
                        Image(systemName: log.beverageKind.systemImage)
                            .foregroundStyle(BioColor.longevity)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(log.amountMillilitres) mL \(log.beverageKind.displayName)")
                                .font(.subheadline.weight(.medium))
                            let time = log.loggedAt.formatted(date: .omitted, time: .shortened)
                            Text("\(log.effectiveHydrationMillilitres) mL net · \(time)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            Task { await wellness.deleteWaterLog(log) }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }
}
