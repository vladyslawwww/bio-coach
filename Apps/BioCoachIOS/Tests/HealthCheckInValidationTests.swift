import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: Verify HealthCheckInDraft validation, precision, locale parsing, and safe nutrition formatting
@testable import BioCoachIOS

@Suite("BioCoachIOS Check-In Draft Validation & Nutrition Presentation")
@MainActor
struct HealthCheckInValidationTests {
    @Test("AC-2: Mood-only edit preserves exact decimal macros without rounding drift")
    func moodOnlyEditPreservesExactDecimalMacros() async {
        let store = HealthStore(
            dataSource: FakeHealthKitDataSource(initialStatus: .sharingDenied),
            repository: InMemoryHealthSnapshotRepository(),
            calendar: AppLaunchScenario.fixtureCalendar,
            locale: Locale(identifier: "en_US_POSIX"),
            now: { AppLaunchScenario.fixtureDate }
        )

        store.draft = HealthCheckInDraft(
            mood: 3,
            energy: 4,
            stress: 2,
            caloriesText: "2150",
            proteinText: "12.34",
            carbsText: "45.67",
            fatText: "8.91"
        )
        await store.saveCheckIn()
        #expect(store.validationError == nil)
        #expect(store.todayManualRecord?.nutrition?.measuredProteinGrams == 12.34)
        #expect(store.draft.proteinText == "12.34")

        store.startEditing()
        store.draft.mood = 5
        await store.saveCheckIn()
        #expect(store.todayManualRecord?.mood?.moodScore == 5)
        #expect(store.todayManualRecord?.nutrition?.measuredProteinGrams == 12.34)
        #expect(store.todayManualRecord?.nutrition?.measuredCarbsGrams == 45.67)
        #expect(store.todayManualRecord?.nutrition?.measuredFatGrams == 8.91)
    }

    @Test("AC-2: Decimal-comma locale parses 12,5 losslessly and preserves blank vs genuine zero")
    func decimalCommaInputAndMissingVsZeroRoundTrip() async {
        let polishLocale = Locale(identifier: "pl_PL")
        let store = HealthStore(
            dataSource: FakeHealthKitDataSource(initialStatus: .sharingDenied),
            repository: InMemoryHealthSnapshotRepository(),
            calendar: AppLaunchScenario.fixtureCalendar,
            locale: polishLocale,
            now: { AppLaunchScenario.fixtureDate }
        )

        store.draft = HealthCheckInDraft(
            mood: 4,
            energy: 4,
            stress: 2,
            caloriesText: "0",
            proteinText: "12,5",
            carbsText: "",
            fatText: "0"
        )
        await store.saveCheckIn()
        #expect(store.validationError == nil)
        let saved = store.todayManualRecord?.nutrition
        #expect(saved?.measuredCaloriesKcal == 0)
        #expect(saved?.measuredProteinGrams == 12.5)
        #expect(saved?.measuredCarbsGrams == nil)
        #expect(saved?.measuredFatGrams == 0)
        #expect(store.draft.caloriesText == "0")
        #expect(store.draft.proteinText == "12,5")
        #expect(store.draft.carbsText.isEmpty)
        #expect(store.draft.fatText == "0")
    }

    @Test("AC-2: Invalid text and huge out-of-range pasted values fail validation without trapping")
    func invalidAndOutOfRangeInputsSurfaceValidationErrorWithoutCrashing() async {
        let store = HealthStore(
            dataSource: FakeHealthKitDataSource(initialStatus: .sharingDenied),
            repository: InMemoryHealthSnapshotRepository(),
            calendar: AppLaunchScenario.fixtureCalendar,
            locale: Locale(identifier: "en_US_POSIX"),
            now: { AppLaunchScenario.fixtureDate }
        )

        let invalidDrafts = [
            HealthCheckInDraft(caloriesText: "abc"),
            HealthCheckInDraft(proteinText: "-5"),
            HealthCheckInDraft(proteinText: "10000000000000000000"),
            HealthCheckInDraft(carbsText: "1e19"),
            HealthCheckInDraft(caloriesText: "10000000000000000000"),
            HealthCheckInDraft(caloriesText: "2150.5"),
            HealthCheckInDraft(fatText: "5001"),
        ]
        for badDraft in invalidDrafts {
            store.draft = badDraft
            await store.saveCheckIn()
            #expect(store.validationError != nil)
            #expect(!store.hasSavedManualCheckIn)
        }
    }

    @Test("AC-1: NutritionDisplayFormatter renders missing, mixed provenance, and Fitatu badge")
    func nutritionDisplayFormatterHandlesMissingAndMixedSources() {
        let posix = Locale(identifier: "en_US_POSIX")
        #expect(NutritionDisplayFormatter.metricsSummary(for: nil, locale: posix) == "—")
        #expect(NutritionDisplayFormatter.badgeText(for: nil) == nil)

        let mixed = DailyNutrition(
            measuredCaloriesKcal: 600,
            measuredProteinGrams: 145,
            measuredCarbsGrams: nil,
            measuredFatGrams: nil,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .appleHealth,
            caloriesSource: .appleHealth,
            proteinSource: .fitatuViaHealthKit
        )
        #expect(NutritionDisplayFormatter.badgeText(for: mixed) == "Fitatu + Health")
        #expect(
            NutritionDisplayFormatter.metricsSummary(for: mixed, locale: posix)
                == "600 kcal (Health) • 145g P (Fitatu) • — C • — F"
        )

        let macroOnlyFitatu = DailyNutrition(
            measuredCaloriesKcal: nil,
            measuredProteinGrams: 145,
            measuredCarbsGrams: 210,
            measuredFatGrams: nil,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .fitatuViaHealthKit
        )
        #expect(NutritionDisplayFormatter.badgeText(for: macroOnlyFitatu) == "Fitatu via HealthKit")
        #expect(
            NutritionDisplayFormatter.metricsSummary(for: macroOnlyFitatu, locale: posix)
                == "— kcal • 145g P • 210g C • — F"
        )
    }

    @Test("AC-1, AC-2: NutritionDisplayFormatter renders genuine zero and extreme values safely")
    func nutritionDisplayFormatterHandlesMeasuredZeroAndExtremeValues() {
        let posix = Locale(identifier: "en_US_POSIX")
        let measuredZero = DailyNutrition(
            measuredCaloriesKcal: 0,
            measuredProteinGrams: 0,
            measuredCarbsGrams: nil,
            measuredFatGrams: nil,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .manualEntry
        )
        #expect(
            NutritionDisplayFormatter.metricsSummary(for: measuredZero, locale: posix)
                == "0 kcal • 0g P • — C • — F"
        )

        // Range-safe formatting for any huge finite decoded double (never traps at Int(value)).
        let huge = DailyNutrition(
            measuredCaloriesKcal: 2000,
            measuredProteinGrams: 1e19,
            measuredCarbsGrams: 12.34,
            measuredFatGrams: nil,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .manualEntry
        )
        #expect(!NutritionDisplayFormatter.metricsSummary(for: huge, locale: posix).isEmpty)
        #expect(NutritionDisplayFormatter.manualSummary(for: huge, locale: posix).contains("12.34g C"))
    }
}
