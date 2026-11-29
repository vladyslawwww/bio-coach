import BioCoachDomain
import SwiftUI

struct CalendarRecommendationSection: View {
    let viewModel: CalendarPlanViewModel
    let dayPlan: CalendarDayPlanResult

    var body: some View {
        VStack(spacing: 12) {
            gymCard
            walkCard
        }
    }

    private var gymCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            gymCardContent
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityIdentifier(AccessibilityID.calendarSlotCard)
    }

    @ViewBuilder
    private var gymCardContent: some View {
        switch dayPlan.gymRecommendation {
        case let .slot(block):
            Text("Recommended Gym Slot")
                .font(.headline)
            Text(viewModel.formatSlotSummary(block))
                .font(.title3.bold())
            Text("Free window computed with \(viewModel.baseRequest.bufferMinutes)-min buffers.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Schedule Gym Block") {
                Task { await viewModel.scheduleGymRecommendation() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.calendarScheduleButton)

        case let .mvsFallback(block, explanation):
            Text("15-min Minimum Viable Session")
                .font(.headline)
            Text(viewModel.formatSlotSummary(block))
                .font(.title3.bold())
            Text(explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Schedule 15-min MVS") {
                Task { await viewModel.scheduleGymRecommendation() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.calendarMVSFallbackButton)

        case let .noFit(reason):
            Text("Gym Window")
                .font(.headline)
            Text(reason)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var walkCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            walkCardContent
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityIdentifier(AccessibilityID.calendarWalkSlotCard)
    }

    @ViewBuilder
    private var walkCardContent: some View {
        switch dayPlan.walkRecommendation {
        case let .slot(block):
            Text("Recommended Walk")
                .font(.headline)
            Text(viewModel.formatSlotSummary(block))
                .font(.title3.bold())
            Button("Schedule Walk") {
                Task { await viewModel.scheduleWalkRecommendation() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.calendarScheduleWalkButton)

        case let .mvsFallback(block, explanation):
            Text("Short Walk Option")
                .font(.headline)
            Text(viewModel.formatSlotSummary(block))
                .font(.title3.bold())
            Text(explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Schedule Walk") {
                Task { await viewModel.scheduleWalkRecommendation() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.calendarScheduleWalkButton)

        case let .noFit(reason):
            Text("Walk Window")
                .font(.headline)
            Text(reason)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
