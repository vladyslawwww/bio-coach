import BioCoachPersistence
import SwiftUI

extension CoachPreferenceControls {
    var dateBinding: Binding<Date> {
        Binding(
            get: { Self.date(for: draftMinute) },
            set: { draftMinute = Self.minute(from: $0) }
        )
    }

    func refresh() async {
        do {
            snapshot = try await repository.fetch()
            if let value = snapshot.preferredMinuteOfDay {
                draftMinute = value
            }
        } catch {
            statusMessage = "Could not load the saved preference."
        }
    }

    func confirmInference() async {
        do {
            snapshot = try await repository.confirmInference()
            statusMessage = "Saved \(label(snapshot.preferredMinuteOfDay ?? draftMinute))."
        } catch {
            statusMessage = "Could not save this preference."
        }
    }

    func saveCorrection() async {
        do {
            guard try await repository.correct(minuteOfDay: draftMinute) != nil else { return }
            await refresh()
            statusMessage = "Saved \(label(draftMinute))."
        } catch {
            statusMessage = "Could not save this preference."
        }
    }

    func undoCorrection(_ change: CoachPreferenceUndo) async {
        do {
            let didUndo = try await repository.undo(change)
            await refresh()
            statusMessage = didUndo ? "Preference undo saved." : "A newer edit was kept."
        } catch {
            statusMessage = "Could not undo this preference."
        }
    }

    func label(_ minute: Int) -> String {
        let hour = minute / 60
        let remainder = minute % 60
        return String(format: "%02d:%02d", hour, remainder)
    }
}
