public import Foundation
public import SpindleDomain

/// Keeps the food goals the user set.
public actor NutritionGoalRepository {
    private struct Goals: Codable {
        var agreement: NutritionTargetAgreement?
        var dailyGoals: NutritionDailyTarget?
    }

    private let file: URL?
    private var memory = Goals()

    public init(file: URL?) {
        self.file = file
    }

    public func loadTargetAgreement() throws -> NutritionTargetAgreement? {
        try readGoals().agreement
    }

    public func saveTargetAgreement(_ agreement: NutritionTargetAgreement?) throws {
        var stored = try readGoals()
        stored.agreement = agreement
        try writeGoals(stored)
    }

    public func loadDailyGoals() throws -> NutritionDailyTarget? {
        try readGoals().dailyGoals
    }

    public func saveDailyGoals(_ goals: NutritionDailyTarget?) throws {
        var stored = try readGoals()
        stored.dailyGoals = goals
        try writeGoals(stored)
    }

    private func readGoals() throws -> Goals {
        guard let file else { return memory }
        return try JSONFileStorage.read(Goals.self, from: file, default: Goals())
    }

    private func writeGoals(_ stored: Goals) throws {
        guard let file else {
            memory = stored
            return
        }
        try JSONFileStorage.write(stored, to: file)
    }
}
