public import SpindleDomain

/// Finds settings that do not fit the goals or the last four weeks. Fixed rules, so it needs no AI and no
/// connection, and it never changes anything itself.
public enum SuggestionEngine {
    /// With fewer days of use, a habit cannot be told from a coincidence.
    static let enoughDays = 14
    static let enoughTimes = 8

    struct Context {
        let input: HistoricalAnalytics3DEngine.Input
        let goals: GoalSettings
        let config: DailyRoutineConfig
        let use: StepUse
    }

    /// What the goals need first, then what makes the day shorter, then the rest.
    public static func suggestions(
        archive: DailyRoutineArchive, goals: GoalSettings, input: HistoricalAnalytics3DEngine.Input
    ) -> [Suggestion] {
        let context = Context(
            input: input,
            goals: goals,
            config: archive.config,
            use: StepUse(archive: archive, input: input)
        )
        let kinds = RoutineItemKind.allCases
        let found = needed(context)
            + kinds.compactMap { unused($0, context) }
            + kinds.compactMap { moved($0, context) }
            + kinds.compactMap { missing($0, context) }
            + goalChanges(context)
        // Two rules can ask for the same step. The goal's reason is the one worth showing.
        return found.reduce(into: []) { kept, next in
            if !kept.contains(where: { $0.id == next.id }) {
                kept.append(next)
            }
        }
    }
}
