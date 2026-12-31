import BioCoachDomain
import BioCoachPersistence
import SwiftUI

extension CoachReassessmentView {
    func save() async {
        isSaving = true
        defer { isSaving = false }
        let previousGoals = goals.current
        let config = routine.archive.config
        let parsedWeight = Double(weightTarget.replacingOccurrences(of: ",", with: "."))
        if !weightTarget.isEmpty, parsedWeight.map({ (-2 ... 2).contains($0) }) != true {
            status = "Enter a valid weekly weight change or leave it blank."
            return
        }
        let newGoals = ProgressGoals(workoutDaysPerWeek: workoutTarget, weightChangeKgPerWeek: parsedWeight)
        do {
            let itemID = config.item(kind: .bodyMeasurements)?.id ?? RoutineItemKind.bodyMeasurements.rawValue
            let updatedRoutine = try config.updatingItem(id: itemID, cadenceDays: cadence)
            let record = try CoachHealthRecord(
                id: UUID(),
                category: .reassessment,
                name: reason.rawValue,
                recordedAt: .now,
                notes: notes,
                triggers: [reason.rawValue],
                phase: reassessmentSummary
            )
            guard await goals.replace(newGoals, ifCurrent: previousGoals) else {
                status = "Goals changed. Reopen this form and try again."
                return
            }
            try await saveRoutineAndRecord(updatedRoutine, previousRoutine: config, record: record)
            await refreshHistory()
            status = "Reassessment saved."
        } catch {
            if goals.current == newGoals, newGoals != previousGoals {
                _ = await goals.replace(previousGoals, ifCurrent: newGoals)
            }
            status = "Could not save your reassessment."
        }
    }

    private var reassessmentSummary: String {
        let training = workoutTarget.map { "\($0) workout days per week" } ?? "No workout target"
        return "\(training) · Measurements every \(cadence) days"
    }

    private func saveRoutineAndRecord(
        _ config: DailyRoutineConfig, previousRoutine: DailyRoutineConfig, record: CoachHealthRecord
    ) async throws {
        guard await routine.replaceConfig(config, ifCurrent: previousRoutine)
        else { throw CancellationError() }
        do {
            guard try await CoachHealthRecordRepository.local.replace(
                id: record.id,
                expected: nil,
                with: record
            )
            else { throw CancellationError() }
        } catch {
            _ = await routine.replaceConfig(previousRoutine, ifCurrent: config)
            throw error
        }
    }

    func refreshHistory() async {
        do {
            records = try await CoachHealthRecordRepository.local.records().filter {
                $0.category == .reassessment
            }.sorted { $0.recordedAt > $1.recordedAt }
        } catch { status = "Could not read reassessment history." }
    }

    func delete(_ record: CoachHealthRecord) async {
        do {
            _ = try await CoachHealthRecordRepository.local.replace(
                id: record.id,
                expected: record,
                with: nil
            )
            await refreshHistory()
        } catch { status = "Could not delete the reassessment." }
    }
}
