import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    func confirmPause() async {
        guard let proposal = snapshot.pendingPauseProposal else { return }
        do {
            try await repository.confirmPauseProposal(id: proposal.id)
            await refresh()
            NotificationCenter.default.post(name: .bioCoachRecoveryReminderSettingsChanged, object: nil)
            status = "Routine pause confirmed. Your logs stay available."
        } catch {
            status = "Could not confirm this routine pause. Review the dates and try again."
        }
    }

    func dismissPauseProposal() async {
        guard let proposal = snapshot.pendingPauseProposal else { return }
        do {
            try await repository.dismissPauseProposal(id: proposal.id)
            await refresh()
            status = "No routine pause was applied."
        } catch {
            status = "Could not dismiss this routine pause."
        }
    }

    func endPause(at date: Date) async {
        do {
            try await repository.endPause(at: date)
            await refresh()
            NotificationCenter.default.post(name: .bioCoachRecoveryReminderSettingsChanged, object: nil)
            status = "Routine pause ended. Current evidence will guide the next plan."
        } catch {
            status = "Could not resume this routine."
        }
    }
}
