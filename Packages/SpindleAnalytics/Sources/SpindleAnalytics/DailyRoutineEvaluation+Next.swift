import SpindleDomain

extension DailyRoutineEvaluation {
    /// What would move a pillar on now. Nothing that was skipped today is asked for again, and once the day
    /// is
    /// closed nothing is.
    func next(for pillar: PillarKind, parts: [PillarPart]) -> NextAction? {
        let isClosed = items.contains { $0.item.kind == .eveningCloseout && $0.status.isDoneOrSkipped }
        guard !isClosed else { return nil }
        return candidates(for: pillar, parts: parts).first { !isSkipped($0) }
    }

    private func candidates(for pillar: PillarKind, parts: [PillarPart]) -> [NextAction] {
        switch pillar {
        case .food:
            guard !parts.isEmpty else { return [.eat] }
            let open = parts.filter { !$0.isMet }
            let isOver = open.contains { $0.next == nil }
            return open.compactMap(\.next).filter { $0 != .eat || !isOver }
        case .movement: return [.walk]
        case .strength: return [.train]
        case .mind: return [.checkIn]
        case .sleep: return []
        }
    }

    private func isSkipped(_ action: NextAction) -> Bool {
        let kind: RoutineItemKind? = switch action {
        case .drink: .hydrationTarget
        case .train: .workoutOrMVS
        case .checkIn: .moodEnergyCheckIn
        case .weighIn, .eat, .walk, .windDown, .rest, .covered: nil
        }
        return items.contains { $0.item.kind == kind && $0.status == .skipped }
    }
}
