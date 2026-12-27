import BioCoachDomain
import BioCoachPersistence
import Foundation

extension CalendarPlanner {
    func proposeRoutinePauseIfNeeded(in availability: DateInterval?) async throws {
        guard let availability, !selected.isEmpty else { return }
        let busy = try await source.fetchBusyWindows(
            calendarIds: selected,
            startDate: availability.start,
            endDate: availability.end
        )
        let repository = routineRepository
        let snapshot = try await repository.snapshot()
        guard
            snapshot.pendingPauseProposal == nil,
            snapshot.routinePause?.isActive(at: Date()) != true,
            let proposal = try RoutinePauseProposalDetector.proposal(from: busy, createdAt: Date())
        else {
            routinePauseProposal = snapshot.pendingPauseProposal
            return
        }
        try await repository.proposePause(proposal)
        routinePauseProposal = proposal
        message = "Your calendar may show a holiday or trip. Review the proposed routine pause below."
    }

    func loadRoutinePauseProposal() async {
        do {
            routinePauseProposal = try await routineRepository.snapshot().pendingPauseProposal
        } catch {
            message = "A saved routine pause suggestion could not be loaded."
        }
    }

    func confirmRoutinePause() async {
        guard let routinePauseProposal else { return }
        do {
            try await routineRepository.confirmPauseProposal(id: routinePauseProposal.id)
            self.routinePauseProposal = nil
            message = "Routine pause confirmed for the selected dates."
        } catch {
            message = "Could not confirm this routine pause. Review the dates and try again."
        }
    }

    func dismissRoutinePauseProposal() async {
        guard let routinePauseProposal else { return }
        do {
            try await routineRepository.dismissPauseProposal(id: routinePauseProposal.id)
            self.routinePauseProposal = nil
            message = "No routine pause was applied."
        } catch {
            message = "Could not dismiss this routine pause."
        }
    }
}
