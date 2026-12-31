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
    let motivation: DailyMotivationSnapshot
    @Binding var sensorySafeMode: Bool
    let onOpenAnalytics: (AnalyticsLens) -> Void
    let onOpenMilestones: () -> Void
    let onOpenSetup: () -> Void

    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric(relativeTo: .caption) var footerHeight: CGFloat = 32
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: BioSpacing.md) {
                    HealthScoreHero(snapshot: motivation)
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
                }
                .padding(BioSpacing.md)
                .padding(.bottom, 40)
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
                    sensorySafeMode: $sensorySafeMode,
                    onOpenSetup: {
                        showSettings = false
                        onOpenSetup()
                    }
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
}
