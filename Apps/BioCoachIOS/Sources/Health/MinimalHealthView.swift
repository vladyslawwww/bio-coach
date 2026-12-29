import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

/// Calm, uncluttered Health hub with 1-tap check-ins, bottle hydration, stack/caffeine, and drill-down
/// sheets.
struct MinimalHealthView: View {
    @Bindable var health: HealthStore
    @Bindable var wellness: WellnessRoutineStore
    @Bindable var measurements: MeasurementCheckInStore
    let goals: ProgressGoalStore
    @Binding var sensorySafeMode: Bool
    let onOpenAnalytics: (AnalyticsLens) -> Void
    let onOpenMilestones: () -> Void

    @Environment(\.colorScheme) var colorScheme
    @State var mood: Int = 3
    @State var energy: Int = 3
    @State var stress: Int = 3
    @State var selectedTags: Set<String> = []
    @State var showBodySheet = false
    @State var showHydrationSheet = false
    @State var showSupplementsSheet = false
    @State var showCaffeineSheet = false
    @State var showNutritionSheet = false
    @State private var showSettings = false
    @State var feedbackNotice: String?

    private var today: DailyHealthSnapshot? {
        health.todaySnapshot
    }

    private var latestWeightTrend: WeightTrendPoint? {
        HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.snapshot.dailyWeighIns(through: health.now(), calendar: health.calendar)
        ).last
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
                    hydrationCard
                    supplementsAndCaffeineRow
                    quickCheckInCard
                }
                .padding(BioSpacing.md)
            }
            .bioCanvasBackground()
            .navigationTitle("Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { onOpenAnalytics(.recovery) } label: {
                        Image(systemName: "cube.transparent")
                    }
                    .accessibilityLabel("Open 3D Analytics")
                    .accessibilityIdentifier(AccessibilityID.healthAnalyticsButton)

                    Button(action: onOpenMilestones) {
                        Label("Progress & Awards", systemImage: "trophy")
                    }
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
                    selectedTags = Set(saved.tags)
                }
            }
            .sheet(isPresented: $showSettings) {
                MinimalHealthSettingsSheet(
                    health: health,
                    measurements: measurements,
                    sensorySafeMode: $sensorySafeMode
                )
            }
            .sheet(isPresented: $showHydrationSheet) {
                HydrationSheet(wellness: wellness)
            }
            .sheet(isPresented: $showSupplementsSheet) {
                SupplementStackSheet(wellness: wellness)
            }
            .sheet(isPresented: $showCaffeineSheet) {
                CaffeineSheet(wellness: wellness)
            }
            .sheet(isPresented: $showBodySheet) {
                BodyMetricsSheet(measurements: measurements, health: health, goals: goals) { message in
                    feedbackNotice = message
                }
            }
            .sheet(isPresented: $showNutritionSheet) {
                QuickNutritionSheet(health: health) { message in
                    feedbackNotice = message
                }
            }
        }
    }

    private var metricsGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: BioSpacing.sm),
            GridItem(.flexible(), spacing: BioSpacing.sm),
        ]
        let weightValue = latestWeightTrend.map {
            String(format: "%.1f kg", $0.scaleWeightKg)
        } ?? "Tap to log"
        let weightSub = latestWeightTrend.map { String(format: "Trend %.1f kg", $0.trendWeightKg) }

        return LazyVGrid(columns: columns, spacing: BioSpacing.sm) {
            Button { onOpenAnalytics(.recovery) } label: {
                statTile(
                    title: "Steps",
                    value: today?.measuredSteps.map { $0.formatted() } ?? "No data",
                    subtitle: nil,
                    icon: "figure.walk",
                    accent: BioColor.longevity
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.healthStepsTile)

            Button { onOpenAnalytics(.recovery) } label: {
                statTile(
                    title: "Sleep",
                    value: today?.sleep.map { String(format: "%.1f h", $0.durationHours) } ?? "No data",
                    subtitle: today?.heart?.hrvMilliseconds.map { String(format: "HRV %.0f ms", $0) },
                    icon: "bed.double.fill",
                    accent: BioColor.readiness
                )
            }
            .buttonStyle(.plain)

            Button { showNutritionSheet = true } label: {
                statTile(
                    title: "Nutrition",
                    value: today?.nutrition.map { "\($0.caloriesKcal) kcal" } ?? "Tap to log",
                    subtitle: today?.nutrition.map { String(format: "%.0f g protein", $0.proteinGrams) },
                    icon: "fork.knife",
                    accent: BioColor.physique
                )
            }
            .buttonStyle(.plain)

            Button { showBodySheet = true } label: {
                statTile(
                    title: "Body & Photos",
                    value: weightValue,
                    subtitle: weightSub,
                    icon: "scalemass.fill",
                    accent: BioColor.strength
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.healthWeightTile)
        }
    }

    private func statTile(
        title: String,
        value: String,
        subtitle: String?,
        icon: String,
        accent: Color
    ) -> some View {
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
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
