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
        let seconds = date.timeIntervalSinceReferenceDate
        let canonical = seconds == 0 ? 0.0 : seconds
        let bits = canonical.bitPattern
        return UUID(uuid: (
            0x42,
            0x43,
            0x43,
            0x4C,
            0x00,
            0x00,
            0x50,
            UInt8(truncatingIfNeeded: kindCode.rawValue),
            UInt8((bits >> 56) & 0xFF),
            UInt8((bits >> 48) & 0xFF),
            UInt8((bits >> 40) & 0xFF),
            UInt8((bits >> 32) & 0xFF),
            UInt8((bits >> 24) & 0xFF),
            UInt8((bits >> 16) & 0xFF),
            UInt8((bits >> 8) & 0xFF),
            UInt8(bits & 0xFF)
        ))
    }
}
