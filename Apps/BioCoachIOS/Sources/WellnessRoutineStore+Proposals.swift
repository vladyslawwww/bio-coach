import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    func moveRoutineAnchor(id: String, to date: Date) async {
        do {
            try await repository.moveRoutineAnchor(id: id, to: date)
            await refresh()
            status = "Routine cues moved with their anchor."
        } catch {
            status = "Could not move the routine cue."
        }
    }

    func approveProposal() async {
        guard let proposal = snapshot.pendingProposal else { return }
        do {
            try await repository.approveProposal(id: proposal.id)
            await refresh()
            status = "Supplement schedule updated."
        } catch {
            status = "Could not approve this proposal. Review the current schedule first."
        }
    }

    func rejectProposal() async {
        guard let proposal = snapshot.pendingProposal else { return }
        do {
            try await repository.rejectProposal(id: proposal.id)
            await refresh()
            status = "Current supplement schedule kept."
        } catch {
            status = "Could not dismiss this proposal."
        }
    }
}
