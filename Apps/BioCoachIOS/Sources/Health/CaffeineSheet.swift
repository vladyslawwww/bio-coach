import BioCoachDomain
import SwiftUI

/// Caffeine tracker with source presets, editable time, half-life bedtime estimate, and limit config.
struct CaffeineSheet: View {
    @Bindable var wellness: WellnessRoutineStore
    @Environment(\.dismiss) private var dismiss

    @State var selectedSource: CaffeineSource = .espresso
    @State var customSourceLabel = ""
    @State var mgText = "65"
    @State var v60VolumeText = String(V60Serving.defaultMillilitres)
    @State var loggedAt = Date()
    @State var notes = ""
    @State private var showPolicyEditor = false
    @State private var limitMg = 400
    @State private var cutoffHour = 14

    var body: some View {
        let policy = wellness.snapshot.effectiveCaffeinePolicy
        let totalMg = wellness.todayCaffeineMg()
        let bedtimeMg = wellness.estimatedBedtimeCaffeineMg()
        let ratio = min(Double(totalMg) / Double(max(policy.dailyLimitMg, 1)), 1.0)

        NavigationStack {
            List {
                summarySection(
                    totalMg: totalMg,
                    limitMg: policy.dailyLimitMg,
                    bedtimeMg: bedtimeMg,
                    ratio: ratio
                )
                if showPolicyEditor {
                    policySection
                }
                logEntrySection
                todayLogsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Caffeine")
            .navigationBarTitleDisplayMode(.inline)
            .bioKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(showPolicyEditor ? "Hide Limits" : "Limits") {
                        showPolicyEditor.toggle()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                limitMg = policy.dailyLimitMg
                cutoffHour = policy.cutoffMinuteOfDay / 60
            }
        }
    }

    private func summarySection(
        totalMg: Int,
        limitMg: Int,
        bedtimeMg: Int,
        ratio: Double
    ) -> some View {
        Section {
            VStack(alignment: .leading, spacing: BioSpacing.sm) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(totalMg) / \(limitMg) mg")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .monospacedDigit()
                        Text("Est. ~\(bedtimeMg) mg still active at 23:00 (5h half-life)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.title3)
                        .foregroundStyle(totalMg > limitMg ? BioColor.physique : BioColor.consistency)
                }
                ProgressView(value: ratio)
                    .tint(totalMg > limitMg ? BioColor.physique : BioColor.consistency)
            }
            .padding(.vertical, 4)
        }
    }

    private var policySection: some View {
        Section("Daily Cap & Sleep Cutoff") {
            Stepper("Daily Limit: \(limitMg) mg", value: $limitMg, in: 100 ... 800, step: 50)
            Stepper("Cutoff Time: \(String(format: "%02d:00", cutoffHour))", value: $cutoffHour, in: 8 ... 22)
            Button("Save Limits") {
                do {
                    let policy = try CaffeinePolicy(
                        dailyLimitMg: limitMg,
                        cutoffMinuteOfDay: cutoffHour * 60
                    )
                    Task {
                        if await wellness.saveCaffeinePolicy(policy) {
                            showPolicyEditor = false
                        }
                    }
                } catch {}
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BioColor.consistency)
        }
    }
}
