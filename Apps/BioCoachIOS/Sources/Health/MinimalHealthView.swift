import BioCoachDomain
import BioCoachPersistence
import SwiftUI

/// Ultra-clean Health glance & 1-tap check-in screen following ADR-0011.
struct MinimalHealthView: View {
    @Bindable var health: HealthStore
    @Bindable var wellness: WellnessRoutineStore
    @Bindable var measurements: MeasurementCheckInStore
    @Binding var sensorySafeMode: Bool

    @Environment(\.colorScheme) var colorScheme
    @State var mood: Int = 3
    @State var energy: Int = 3
    @State var stress: Int = 3
    @State private var showWeightSheet = false
    @State private var weightInput = ""
    @State private var showSettings = false
    @State var feedbackNotice: String?

    private var today: DailyHealthSnapshot? {
        health.todaySnapshot
    }

    private var latestWeightKg: Double? {
        measurements.snapshot.checkIns.reversed()
            .compactMap { $0.readings.first(where: { $0.kind == .weight })?.value }
            .first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: BioSpacing.md) {
                    if let banner = health.bannerMessage {
                        BioStatusBanner(
                            message: banner,
                            systemImage: "info.circle",
                            accent: BioColor.longevity
                        )
                        .accessibilityIdentifier(AccessibilityID.healthStatusBanner)
                    }
                    if let feedbackNotice {
                        BioStatusBanner(
                            message: feedbackNotice,
                            systemImage: "checkmark.circle.fill",
                            accent: BioColor.longevity
                        )
                    }
                    metricsGrid
                    quickCheckInCard
                    quickLogBar
                }
                .padding(BioSpacing.md)
            }
            .bioCanvasBackground()
            .navigationTitle("Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityIdentifier(AccessibilityID.healthSettingsButton)
                }
            }
            .task {
                await health.loadOnAppear()
                await wellness.refresh()
                await measurements.refresh()
                if let saved = health.todaySnapshot?.mood {
                    mood = saved.moodScore
                    energy = saved.energyScore
                    stress = saved.stressScore
                }
            }
            .sheet(isPresented: $showSettings) {
                MinimalHealthSettingsSheet(
                    health: health,
                    sensorySafeMode: $sensorySafeMode
                )
            }
            .alert("Log Body Weight", isPresented: $showWeightSheet) {
                TextField("Weight (kg)", text: $weightInput)
                    .keyboardType(.decimalPad)
                Button("Save", action: saveWeight)
                Button("Cancel", role: .cancel) { weightInput = "" }
            }
        }
    }

    private var metricsGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: BioSpacing.sm),
            GridItem(.flexible(), spacing: BioSpacing.sm),
        ]
        return LazyVGrid(columns: columns, spacing: BioSpacing.sm) {
            statTile(
                title: "Steps",
                value: today?.measuredSteps.map { $0.formatted() } ?? "No data",
                icon: "figure.walk",
                accent: BioColor.longevity
            )
            .accessibilityIdentifier(AccessibilityID.healthStepsTile)

            statTile(
                title: "Sleep",
                value: today?.sleep.map { String(format: "%.1f h", $0.durationHours) } ?? "No data",
                icon: "bed.double.fill",
                accent: BioColor.readiness
            )

            statTile(
                title: "Nutrition",
                value: today?.nutrition.map { "\($0.caloriesKcal) kcal" } ?? "No data",
                icon: "fork.knife",
                accent: BioColor.physique
            )

            Button {
                weightInput = latestWeightKg.map { String(format: "%.1f", $0) } ?? ""
                showWeightSheet = true
            } label: {
                statTile(
                    title: "Body Weight",
                    value: latestWeightKg.map { String(format: "%.1f kg", $0) } ?? "Tap to log",
                    icon: "scalemass.fill",
                    accent: BioColor.strength
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.healthWeightTile)
        }
    }

    private func statTile(title: String, value: String, icon: String, accent: Color) -> some View {
        BioSurfaceCard(tint: accent) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.caption.weight(.semibold)).foregroundStyle(accent)
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
            }
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func saveWeight() {
        let normalized = weightInput.replacingOccurrences(of: ",", with: ".")
        guard let kg = Double(normalized), kg > 20, kg < 350 else { return }
        let entry = MeasurementEntryDraft(
            id: UUID(),
            date: Date(),
            weight: kg,
            waist: nil,
            hip: nil,
            appleHealthWeight: nil,
            photoIDs: [],
            skippedPhoto: true
        )
        Task {
            await measurements.saveCheckIn(entry)
            feedbackNotice = String(format: "Saved %.1f kg", kg)
            weightInput = ""
        }
    }
}
