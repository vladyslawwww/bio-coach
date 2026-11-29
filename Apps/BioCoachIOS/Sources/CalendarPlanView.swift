import SwiftUI

struct CalendarPlanView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var viewModel: CalendarPlanViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerSection
                    syncActions
                    pickerContent
                    recommendationContent
                    undoControl
                    savedPlansContent
                    ManualPlanSection(viewModel: viewModel)
                }
                .padding()
            }
            .task {
                await viewModel.refreshForTabEntry()
            }
            .task {
                await viewModel.observeStoreChanges()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task { await viewModel.refreshOnForeground() }
                }
            }
        }
    }

    @ViewBuilder
    private var headerSection: some View {
        Text("Calendar Planning")
            .font(.largeTitle.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(AccessibilityID.calendarTitle)

        if let banner = viewModel.bannerText {
            Text(banner)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier(AccessibilityID.calendarStatusBanner)
        }
    }

    @ViewBuilder
    private var pickerContent: some View {
        if !viewModel.isOfflineMode, !viewModel.syncState.availableCalendars.isEmpty {
            CalendarPickerSection(
                calendars: viewModel.syncState.availableCalendars,
                selectedIds: viewModel.syncState.selectedCalendarIds,
                onToggle: { id in
                    Task { await viewModel.toggleCalendar(id: id) }
                }
            )
        }
    }

    @ViewBuilder
    private var recommendationContent: some View {
        if !viewModel.isOfflineMode, viewModel.syncState.phase == .ready, let dayPlan = viewModel.dayPlan {
            CalendarRecommendationSection(viewModel: viewModel, dayPlan: dayPlan)
        }
    }

    @ViewBuilder
    private var undoControl: some View {
        if let action = viewModel.lastAction {
            Button(action.buttonTitle) {
                Task { await viewModel.undoLastAction() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.calendarUndoButton)
        }
    }

    @ViewBuilder
    private var savedPlansContent: some View {
        if !viewModel.savedBlocks.isEmpty {
            SavedPlansSection(viewModel: viewModel)
        }
    }

    @ViewBuilder
    private var syncActions: some View {
        if !viewModel.isOfflineMode {
            syncPhaseButton
        }
    }

    @ViewBuilder
    private var syncPhaseButton: some View {
        switch viewModel.syncState.phase {
        case .needsPermission:
            Button("Connect Calendars") {
                Task { await viewModel.connectCalendars() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.calendarRequestAccessButton)

        case .error:
            Button("Retry Sync") {
                Task { await viewModel.retrySync() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.calendarRetryButton)

        case .denied, .restricted, .emptyCalendars, .ready:
            Button("Refresh Calendars") {
                Task { await viewModel.reloadAll() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.calendarRefreshButton)
        }
    }
}
