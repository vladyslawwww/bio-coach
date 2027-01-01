import SpindleDomain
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
            SpindleList {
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
            .spindleKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(showPolicyEditor ? "Hide limits" : "Limits") {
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
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(totalMg) of \(limitMg) mg")
                            .font(SpindleType.display(.title2))
                            .monospacedDigit()
                        Text("About \(bedtimeMg) mg still in you at 23:00")
                            .font(.footnote)
                            .foregroundStyle(SpindlePalette.inkMuted)
                    }
                }
                if totalMg > limitMg {
                    Label("Over your daily limit", systemImage: "exclamationmark.triangle")
                        .font(.subheadline.weight(.semibold))
                }
                ProgressView(value: ratio)
                    .tint(SpindlePalette.ink)
            }
            .padding(.vertical, 4)
        }
    }

    private var policySection: some View {
        Section("Daily cap and sleep cutoff") {
            Stepper("Daily limit: \(limitMg) mg", value: $limitMg, in: 100 ... 800, step: 50)
            Stepper("Cutoff: \(String(format: "%02d:00", cutoffHour))", value: $cutoffHour, in: 8 ... 22)
            Button("Save limits") {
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
            .foregroundStyle(SpindlePalette.ink)
        }
    }
}
