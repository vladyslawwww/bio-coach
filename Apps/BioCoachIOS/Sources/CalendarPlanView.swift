import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import SwiftUI

struct CalendarPlanView: View {
    @State private var scenario: AppLaunchScenario
    @State private var hasScheduledPlan = false

    init(initialScenario: AppLaunchScenario) {
        _scenario = State(initialValue: initialScenario)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Calendar Planning")
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier(AccessibilityID.calendarTitle)

                if let banner = scenario.bannerMessage, scenario != .calendarPopulated {
                    Text(banner)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .padding(12)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityIdentifier(AccessibilityID.calendarStatusBanner)
                }

                if scenario == .calendarPopulated {
                    slotRecommendationCard
                }

                actionControls
            }
            .padding()
        }
    }

    private var slotRecommendationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recommended Gym Slot")
                .font(.headline)
            Text("11:30 - 12:30 (60 min)")
                .font(.title3.bold())
            Text("Free window found with 15-min buffers.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityIdentifier(AccessibilityID.calendarSlotCard)
    }

    @ViewBuilder
    private var actionControls: some View {
        switch scenario {
        case .calendarEmpty:
            Button("Connect Calendars") {
                hasScheduledPlan = false
                scenario = .calendarPopulated
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.calendarRequestAccessButton)

        case .calendarError:
            Button("Retry Sync") {
                hasScheduledPlan = false
                scenario = .calendarPopulated
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.calendarRetryButton)

        case .calendarOffline:
            if hasScheduledPlan {
                Text("Manual plan saved locally")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button("Undo Plan") {
                    hasScheduledPlan = false
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.calendarUndoButton)
            } else {
                Button("Manual Offline Plan") {
                    hasScheduledPlan = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.calendarManualPlanButton)
            }

        case .calendarJammed:
            if hasScheduledPlan {
                Text("15-min MVS scheduled")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button("Undo Plan") {
                    hasScheduledPlan = false
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.calendarUndoButton)
            } else {
                Button("Schedule 15-min MVS") {
                    hasScheduledPlan = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.calendarMVSFallbackButton)
            }

        case .calendarPopulated:
            if hasScheduledPlan {
                Text("Gym block scheduled")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button("Undo Plan") {
                    hasScheduledPlan = false
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.calendarUndoButton)
            } else {
                Button("Schedule Gym Block") {
                    hasScheduledPlan = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.calendarScheduleButton)
            }

        case .empty, .populated, .lateBedtimeAlert, .adhdLowEnergy, .offline, .error:
            EmptyView()
        }
    }
}
