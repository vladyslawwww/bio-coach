import SpindleDomain
import SpindleVision

/// Fills in what people do on a machine, from its name or a scanned placard.
extension FitNotesMachineEditor {
    var kind: GymMachineKind? {
        GymMachineKind.named(draft.name)
    }

    func missing(from kind: GymMachineKind) -> [String] {
        let listed = Set(([draft.exerciseName] + others.map(\.name)).map(TrainingExerciseIdentity.id(for:)))
        return kind.exerciseNames.filter { !listed.contains(TrainingExerciseIdentity.id(for: $0)) }
    }

    func add(_ kind: GymMachineKind) {
        var names = missing(from: kind)
        if draft.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !names.isEmpty {
            draft.exerciseName = names.removeFirst()
            draft.movementGroup = kind.movement
        }
        others += names.map { OtherExercise(name: $0) }
    }

    private var formText: [String] {
        [draft.name, draft.exerciseName, draft.movementGroup.rawValue] + others.map(\.name)
    }

    /// Fills an untouched form. Asks before it replaces anything the user typed or saved.
    func read(_ scan: LabelScan) -> String {
        let lines = scan.rows.map(\.text)
        guard let kind = GymMachineKind.titled(in: lines) else {
            return "The machine's name is not clear. Photograph just the name, or type it in."
        }
        let scanned = ScannedMachine(
            name: [GymMachineKind.maker(in: lines), kind.name].compactMap(\.self).joined(separator: " "),
            kind: kind
        )
        guard formText == replaceable else {
            pending = scanned
            return "Found \(scanned.name)."
        }
        fill(from: scanned)
        return "Found \(scanned.name). Remove any exercises you don't do on it."
    }

    func fill(from scanned: ScannedMachine) {
        draft.name = scanned.name
        draft.exerciseName = ""
        others = []
        add(scanned.kind)
        replaceable = formText
    }
}
