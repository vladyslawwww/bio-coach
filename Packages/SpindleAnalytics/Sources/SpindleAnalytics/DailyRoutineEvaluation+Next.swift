import SpindleDomain

extension DailyRoutineEvaluation {
    /// What would move a pillar on now. Steps that were done or skipped today are not asked for again.
    /// Once the day is closed, nothing is.
    func next(for pillar: PillarKind, parts: [PillarPart]) -> NextAction? {
        let isClosed = items.contains { $0.item.kind == .eveningCloseout && $0.status.isDoneOrSkipped }
        guard !isClosed else { return nil }
        return candidates(for: pillar, parts: parts).first { !isSettled($0) }
    }

    private func candidates(for pillar: PillarKind, parts: [PillarPart]) -> [NextAction] {
        switch pillar {
        case .food:
            guard !parts.isEmpty else { return [.eat] }
            // At the calorie target, missing protein is no reason to eat more today.
            let isFull = parts.contains { $0.next == nil }
            return parts.filter { !$0.isMet }.compactMap(\.next).filter { $0 != .eat || !isFull }
        case .movement: return [.walk]
        case .strength: return [.train]
        case .mind: return [.checkIn]
        case .sleep: return []
        }
    }

    private func isSettled(_ action: NextAction) -> Bool {
        let kind: RoutineItemKind? = switch action {
        case .drink: .hydrationTarget
        case .train: .workoutOrMVS
        case .checkIn: .moodEnergyCheckIn
        case .weighIn, .eat, .walk, .windDown, .rest, .covered: nil
        }
        return items.contains { $0.item.kind == kind && $0.status.isDoneOrSkipped }
    }
}
