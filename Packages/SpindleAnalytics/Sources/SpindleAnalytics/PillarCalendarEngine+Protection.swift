import Foundation
public import SpindleDomain

extension PillarCalendarEngine {
    static func applyProtection(
        detail: PillarDayDetail,
        priorStatus: PillarGoalStatus?,
        context: PillarProtectionContext
    ) -> PillarDayDetail {
        guard detail.status == .open else { return detail }
        if context.isPaused {
            return protectedDetail(detail, actual: "Paused", parts: [])
        }
        if detail.pillar == .strength, priorStatus == .met {
            return protectedDetail(detail, actual: "Recovery day")
        }
        if !context.isToday, priorStatus == .met {
            return protectedDetail(detail, actual: "Rest day")
        }
        return detail
    }

    /// Protection keeps a day from looking missed. It does not raise the progress, so averages stay true.
    private static func protectedDetail(
        _ detail: PillarDayDetail,
        actual: String,
        parts: [PillarPart]? = nil
    ) -> PillarDayDetail {
        PillarDayDetail(
            pillar: detail.pillar,
            status: .protected,
            goalSummary: detail.goalSummary,
            actualSummary: actual,
            progress: detail.progress,
            parts: parts ?? detail.parts
        )
    }

    /// How full each pillar was on average, over the days that have something to go by.
    public static func averages(of days: [PillarCalendarDay]) -> [PillarKind: Double] {
        PillarKind.allCases.reduce(into: [:]) { result, pillar in
            let known = days.compactMap { $0.detail(for: pillar) }.filter { !$0.parts.isEmpty }
            guard !known.isEmpty else { return }
            result[pillar] = known.reduce(0) { $0 + $1.progress } / Double(known.count)
        }
    }
}
