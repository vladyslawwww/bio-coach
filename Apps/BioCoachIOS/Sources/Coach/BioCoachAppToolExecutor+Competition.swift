import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence

extension BioCoachAppToolExecutor {
    func readCompetitionResult(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let tool = "get_competition_result"
        do {
            let archive = try await CompetitionArchive.load()
            let saved = CompetitionBookmark().reference
            let key = args["reference"] == nil ? saved : args["reference"]?.stringValue
            guard
                let reference = key,
                let entry = archive.entry(reference: reference)
            else {
                return errorOutcome(tool: tool, message: "Select a published result and use its reference.")
            }
            let lifts: [BYOKJSONValue] = CompetitionArchive.Lift.allCases.map { lift in
                let placement = archive.placement(of: entry, lift: lift)
                return .object([
                    "lift": .string(lift.rawValue),
                    "kg": .number(entry.best(lift)),
                    "entries": placement.map { .number(Double($0.sample)) } ?? .null,
                    "below": placement.map { .number(Double($0.below)) } ?? .null,
                    "tied_including_result": placement.map { .number(Double($0.equal)) } ?? .null,
                ])
            }
            return BYOKToolExecutionOutcome(
                output: .object([
                    "reference": .string(reference),
                    "saved": .bool(saved == reference),
                    "source": .string("OpenPowerlifting OpenIPF 2025, snapshot 2026-12-25 a3d94123"),
                    "cohort": .string(
                        "Sanctioned raw full power, tested division. Individual tests unknown."
                    ),
                    "scope": .string("Competition entries only. Suppress ranks for null counts (under 100)."),
                    "age_band": .string(entry.band),
                    "sex": .string(entry.sex),
                    "weight_class_kg": .string(entry.category),
                    "lifts": .array(lifts),
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: tool,
                    title: "Checked competition result",
                    detail: "OpenIPF 2025"
                )
            )
        } catch {
            return errorOutcome(tool: tool, message: "Competition archive unavailable.")
        }
    }
}
