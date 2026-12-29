import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence

extension BioCoachAppToolExecutor {
    private struct BookmarkUndo: Codable {
        let previous: String?
        let applied: String?
    }

    func saveCompetitionResult(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let tool = "set_competition_result"
        let store = CompetitionBookmark()
        let previous = store.reference
        let reference = args["reference"]?.stringValue
        if let reference {
            do {
                let archive = try await CompetitionArchive.load()
                guard archive.entry(reference: reference) != nil else {
                    return errorOutcome(tool: tool, message: "Unknown competition reference.")
                }
            } catch {
                return errorOutcome(tool: tool, message: "Competition archive unavailable.")
            }
        } else if args["reference"] != .null {
            return errorOutcome(tool: tool, message: "Provide a reference or null to clear.")
        }
        let change = BookmarkUndo(previous: previous, applied: reference)
        guard
            let undo = encodeUndoPayload(prefix: "restore_competition", value: change),
            store.replace(reference, ifCurrent: previous)
        else {
            return errorOutcome(tool: tool, message: "Selection changed. Read it again before updating.")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["reference": reference.map(BYOKJSONValue.string) ?? .null]),
            actionRecord: CoachToolActionRecord(
                toolName: tool,
                title: reference == nil ? "Cleared competition selection" : "Saved competition selection",
                detail: "Local OpenIPF reference",
                isMutation: true,
                undoPayload: undo
            )
        )
    }

    func undoCompetitionResult(_ value: String) -> Bool {
        guard let change: BookmarkUndo = decodeUndoPayload(base64: value) else { return false }
        return CompetitionBookmark().replace(change.previous, ifCurrent: change.applied)
    }
}
