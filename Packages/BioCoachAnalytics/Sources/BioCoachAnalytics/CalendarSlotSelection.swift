import BioCoachDomain
import Foundation

extension CalendarSlotPlanner {
    enum DeterministicKindCode: Int {
        case gym = 1
        case walk = 2
        case gymMinimumViableSession = 3
        case shortWalkFallback = 4
    }

    func selectGymSlot(
        from freeIntervals: [CalendarTimeInterval],
        request: CalendarPlanRequest
    ) -> CalendarSlotRecommendation {
        if
            let full = freeIntervals
                .first(where: { $0.durationMinutes >= request.preferredGymDurationMinutes })
        {
            return .slot(
                makeBlock(
                    startDate: full.startDate,
                    durationMinutes: request.preferredGymDurationMinutes,
                    kind: .gym,
                    kindCode: .gym,
                    createdAt: request.targetDate
                )
            )
        }
        let mvsMinutes = CalendarPlanRequest.minimumViableSessionMinutes
        if
            request.allowMVSFallback,
            let mvs = freeIntervals.first(where: { $0.durationMinutes >= mvsMinutes })
        {
            let block = makeBlock(
                startDate: mvs.startDate,
                durationMinutes: mvsMinutes,
                kind: .minimumViableSession,
                kindCode: .gymMinimumViableSession,
                createdAt: request.targetDate
            )
            let explanation = "No \(request.preferredGymDurationMinutes)-minute gym slot fits. "
                + "Protected momentum with a \(mvsMinutes)-minute Minimum Viable Session."
            return .mvsFallback(block: block, explanation: explanation)
        }
        return .noFit(
            reason: "No free window of at least \(mvsMinutes) minutes found before wind-down cutoff."
        )
    }

    func selectWalkSlot(
        from freeIntervals: [CalendarTimeInterval],
        request: CalendarPlanRequest
    ) -> CalendarSlotRecommendation {
        let preferred = request.preferredWalkDurationMinutes
        if let full = freeIntervals.first(where: { $0.durationMinutes >= preferred }) {
            return .slot(
                makeBlock(
                    startDate: full.startDate,
                    durationMinutes: preferred,
                    kind: .walk,
                    kindCode: .walk,
                    createdAt: request.targetDate
                )
            )
        }
        let shortMinutes = CalendarPlanRequest.minimumViableSessionMinutes
        if
            request.allowMVSFallback,
            preferred > shortMinutes,
            let short = freeIntervals.first(where: { $0.durationMinutes >= shortMinutes })
        {
            let block = makeBlock(
                startDate: short.startDate,
                durationMinutes: shortMinutes,
                kind: .walk,
                kindCode: .shortWalkFallback,
                createdAt: request.targetDate
            )
            let explanation = "No \(preferred)-minute walk slot fits. "
                + "Suggested a \(shortMinutes)-minute walk to protect movement."
            return .mvsFallback(block: block, explanation: explanation)
        }
        let required = request.allowMVSFallback ? min(preferred, shortMinutes) : preferred
        return .noFit(
            reason: "No free window of at least \(required) minutes found for a walk before wind-down cutoff."
        )
    }

    private func makeBlock(
        startDate: Date,
        durationMinutes: Int,
        kind: PlannedActivityKind,
        kindCode: DeterministicKindCode,
        createdAt: Date
    ) -> PlannedActivityBlock {
        let endDate = startDate.addingTimeInterval(Double(durationMinutes) * 60.0)
        return PlannedActivityBlock(
            validatedId: deterministicBlockId(on: startDate, kindCode: kindCode),
            activityKind: kind,
            startDate: startDate,
            endDate: endDate,
            createdAt: createdAt
        )
    }

    private func deterministicBlockId(on date: Date, kindCode: DeterministicKindCode) -> UUID {
        let epoch = Int(date.timeIntervalSince1970)
        let uuidString = String(format: "00000000-0000-0000-%04x-%012x", kindCode.rawValue, max(0, epoch))
        let fallback = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
        return UUID(uuidString: uuidString) ?? fallback
    }
}
