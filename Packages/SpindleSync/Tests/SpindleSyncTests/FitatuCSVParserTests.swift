import Foundation
import SpindleDomain
import SpindleSync
import SpindleTestSupport
import Testing

@Suite("Fitatu CSV Parser")
struct FitatuCSVParserTests {
    @Test("AC-1: Parses daily summary CSV with ISO and European dates into .fitatuImport records")
    func parsesDailySummaryWithSupportedDateFormats() throws {
        let csv = """
        date,kcal,protein,carbs,fat
        28.11.2026,2300,165.5,240.0,70.5
        2026-10-10T07:30:00Z,2150,152,210,68
        29-11-2026,2280,160,235,69
        2026/11/30 08:45,2420.6,170.25,255.75,"72.25"
        """

        let result = try FitatuCSVParser(
            defaultTargetCaloriesKcal: 2400,
            defaultTargetProteinGrams: 160
        ).parse(csv)

        #expect(result.granularity == .dailySummary)
        #expect(result.rejectedRows.isEmpty)
        #expect(result.deduplicatedDateCount == 0)
        #expect(
            result.days.map(\.id) == [
                "2026-10-10",
                "2026-11-28",
                "2026-11-29",
                "2026-11-30",
            ]
        )

        let day10 = try #require(result.days.first { $0.id == "2026-10-10" })
        #expect(day10.nutrition == DailyNutrition(
            caloriesKcal: 2150,
            proteinGrams: 152,
            carbsGrams: 210,
            fatGrams: 68,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .fitatuImport,
            hasImportedTargets: false
        ))
        #expect(day10.rowCount == 1)

        let day30 = try #require(result.days.last)
        #expect(day30.nutrition.caloriesKcal == 2421)
        #expect(day30.nutrition.proteinGrams == 170.25)
        #expect(day30.nutrition.source == .fitatuImport)

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let comps = utc.dateComponents([.year, .month, .day, .hour], from: day30.day)
        #expect([comps.year, comps.month, comps.day, comps.hour] == [2026, 11, 30, 0])
    }

    @Test("AC-1: Parses Polish semicolon itemized export with UTF-8 BOM, CRLF, and comma decimals")
    func parsesPolishItemizedExportWithCommaDecimalsAndAggregatesByDate() throws {
        let csv = "\u{FEFF}"
            + "Data;Posiłek;Produkt;Kalorie (kcal);Białko (g);Węglowodany (g);Tłuszcze (g)\r\n"
            + "28.11.2026;Śniadanie;Owsianka z mlekiem;320,4;12,5;54,2;6,1\r\n"
            + "28.11.2026;Obiad;Pierś z kurczaka;498,6;56,3;42,0;9,4\r\n"
            + "29.11.2026;Kolacja;Sałatka;1 050,5;41,2;65,8;32,5\r\n"

        let data = Data(csv.utf8)
        let result = try FitatuCSVParser().parse(data: data)

        #expect(result.granularity == .itemizedMeals)
        #expect(result.rejectedRows.isEmpty)
        #expect(result.days.count == 2)

        let day28 = try #require(result.days.first)
        #expect(day28.id == "2026-11-28")
        #expect(day28.rowCount == 2)
        // Independent worked sums:
        // kcal: 320.4 + 498.6 = 819.0 -> 819
        // protein: 12.5 + 56.3 = 68.8
        // carbs: 54.2 + 42.0 = 96.2
        // fat: 6.1 + 9.4 = 15.5
        #expect(day28.nutrition.caloriesKcal == 819)
        #expect(day28.nutrition.proteinGrams == 68.8)
        #expect(day28.nutrition.carbsGrams == 96.2)
        #expect(day28.nutrition.fatGrams == 15.5)
        #expect(day28.nutrition.source == .fitatuImport)

        let day29 = try #require(result.days.last)
        #expect(day29.id == "2026-11-29")
        #expect(day29.nutrition.caloriesKcal == 1051)
        #expect(day29.nutrition.proteinGrams == 41.2)
    }

    @Test("AC-1: Handles RFC 4180 quoted fields, thousands separators, tab delimiter, and optional targets")
    func handlesQuotedFieldsThousandsSeparatorsAndOptionalTargets() throws {
        let quotedCSV = #"""
        date,meal,product,kcal,protein_g,carbs_g,fat_g,target_calories,target_protein
        2026-11-28,Lunch,"Chicken, ""grilled""",1250.5,"82,5","110.25","24,75",2500,175
        2026-11-28,Dinner,"Rice, jasmine","1,020.5","18.5","140.0","6.25",,
        """#

        let quotedResult = try FitatuCSVParser(
            defaultTargetCaloriesKcal: 2100,
            defaultTargetProteinGrams: 140
        ).parse(quotedCSV)

        #expect(quotedResult.rejectedRows.isEmpty)
        let day = try #require(quotedResult.days.first)
        // 1250.5 + 1020.5 = 2271; 82.5 + 18.5 = 101; 110.25 + 140.0 = 250.25; 24.75 + 6.25 = 31.0
        #expect(day.nutrition.caloriesKcal == 2271)
        #expect(day.nutrition.proteinGrams == 101.0)
        #expect(day.nutrition.carbsGrams == 250.25)
        #expect(day.nutrition.fatGrams == 31.0)
        #expect(day.nutrition.targetCaloriesKcal == 2500)
        #expect(day.nutrition.targetProteinGrams == 175)

        let tsv = "Date\tCalories\tProtein\tCarbohydrates\tFat\n"
            + "2024-02-29\t2.150,5\t160,0\t0\t65,0\n"
        let tsvResult = try FitatuCSVParser().parse(tsv)
        let tsvDay = try #require(tsvResult.days.first)
        #expect(tsvDay.id == "2024-02-29")
        #expect(tsvDay.nutrition.caloriesKcal == 2151)
        #expect(tsvDay.nutrition.proteinGrams == 160.0)
        #expect(tsvDay.nutrition.carbsGrams == 0.0)
    }

    @Test("AC-1 accepts the minimum positive nutrition target")
    func minimumPositiveTarget() throws {
        let csv = """
        date,kcal,protein,carbs,fat,target_protein
        2026-11-28,2000,100,150,60,1
        """
        let result = try FitatuCSVParser().parse(csv)
        #expect(result.rejectedRows.isEmpty)
        let day = try #require(result.days.first)
        #expect(day.nutrition.targetProteinGrams == 1)
    }

    @Test("AC-1 & AC-3: Rejects empty files, invalid UTF-8, and missing required columns")
    func rejectsMalformedFilesAtHeaderLevel() {
        let parser = FitatuCSVParser()

        #expect(throws: FitatuCSVParserError.emptyFile) {
            _ = try parser.parse("   \n\r\n  ")
        }

        let invalidUTF8 = Data([0xFF, 0xFE, 0x00, 0x80])
        #expect(throws: FitatuCSVParserError.unreadableEncoding) {
            _ = try parser.parse(data: invalidUTF8)
        }

        #expect(throws: FitatuCSVParserError.missingRequiredColumns(["protein", "fat"])) {
            _ = try parser.parse("date,kcal,carbs\n2026-11-28,2000,200")
        }
    }

    @Test("AC-1 & AC-3: Rejects malformed rows with exact line numbers while keeping valid days")
    func rejectsMalformedRowsAndPreservesValidDays() throws {
        let csv = """
        date,kcal,protein,carbs,fat
        2026-11-27,2200,160,230,70

        ,2100,150,200,65
        2026-02-29,2100,150,200,65
        2026-02-30,2100,150,200,65
        11/28/2026,2100,150,200,65
        2026-11-28 extra,2100,150,200,65
        2026-11-28,abc,150,200,65
        2026-11-28,2100,-12.5,200,65
        2026-11-28,2100,150,12,3,65
        2026-11-28,2100,150,12.3.4,65
        2026-11-28,2100,150
        2026-11-28,2350,170,245,72
        """

        let result = try FitatuCSVParser().parse(csv)

        #expect(result.days.map(\.id) == ["2026-11-27", "2026-11-28"])
        #expect(result.days.last?.nutrition.caloriesKcal == 2350)
        #expect(result.rejectedRows == [
            FitatuCSVRejectedRow(lineNumber: 4, reason: .invalidDate("")),
            FitatuCSVRejectedRow(lineNumber: 5, reason: .invalidDate("2026-02-29")),
            FitatuCSVRejectedRow(lineNumber: 6, reason: .invalidDate("2026-02-30")),
            FitatuCSVRejectedRow(lineNumber: 7, reason: .invalidDate("11/28/2026")),
            FitatuCSVRejectedRow(lineNumber: 8, reason: .invalidDate("2026-11-28 extra")),
            FitatuCSVRejectedRow(lineNumber: 9, reason: .invalidNumber(field: "calories", value: "abc")),
            FitatuCSVRejectedRow(lineNumber: 10, reason: .negativeValue(field: "protein", value: "-12.5")),
            FitatuCSVRejectedRow(lineNumber: 11, reason: .wrongColumnCount(expected: 5, actual: 6)),
            FitatuCSVRejectedRow(lineNumber: 12, reason: .invalidNumber(field: "carbs", value: "12.3.4")),
            FitatuCSVRejectedRow(lineNumber: 13, reason: .wrongColumnCount(expected: 5, actual: 3)),
        ])
    }
}

@Suite("Fitatu CSV Repeated Import and Merge")
struct FitatuCSVImportMergeTests {
    @Test("AC-2 & AC-3: Repeated parsing and duplicate daily rows are deterministic without double-counting")
    func repeatedParsingAndDuplicateDailyRowsDoNotDoubleCount() throws {
        let dailyCSV = """
        date,kcal,protein,carbs,fat
        2026-11-27,2000,145,210,65
        2026-11-27,2250,162,235,70
        2026-11-28,2400,175,250,75
        """
        let parser = FitatuCSVParser()
        let first = try parser.parse(dailyCSV)
        let second = try parser.parse(dailyCSV)

        #expect(first == second)
        #expect(first.deduplicatedDateCount == 1)
        #expect(first.days.count == 2)
        #expect(first.days.first?.nutrition.caloriesKcal == 2250)
        #expect(first.days.first?.nutrition.source == .fitatuImport)

        let headerOnly = try parser.parse("date,kcal,protein,carbs,fat\n")
        #expect(headerOnly.days.isEmpty)
        #expect(headerOnly.rejectedRows.isEmpty)
    }

    @Test("AC-2 & AC-3: Repeated merge with HealthSnapshotMerger prevents double-counting and keeps priority")
    func repeatedMergePreservesSourcePrecedenceAndWorkouts() throws {
        let csv = """
        date,kcal,protein,carbs,fat
        2026-11-27,2250,162,235,70
        2026-11-28,2400,175,250,75
        """
        let imported = try FitatuCSVParser().parse(csv)
        let day27Date = try #require(imported.days.first?.day)
        let day28Date = try #require(imported.days.last?.day)

        let manualDay27 = makeSnapshot(
            id: "2026-11-27",
            day: day27Date,
            steps: 7800,
            calories: 1900,
            source: .manualEntry
        )
        let workout = WorkoutSession(
            id: UUID(),
            startedAt: day28Date,
            durationMinutes: 45,
            sets: [],
            source: .appleWatch
        )
        let healthKitDay28 = makeSnapshot(
            id: "2026-11-28",
            day: day28Date,
            steps: 10200,
            calories: 2410,
            source: .fitatuViaHealthKit,
            workouts: [workout]
        )

        let merger = HealthSnapshotMerger()
        let mergedOnce = merger
            .merge([manualDay27, healthKitDay28] + imported.days.map { $0.asDailyHealthSnapshot() })
        let mergedTwice = merger
            .merge(mergedOnce + imported.days.map { $0.asDailyHealthSnapshot() } + [healthKitDay28])

        #expect(mergedOnce == mergedTwice)
        let reconciled27 = try #require(mergedTwice.first { $0.id == "2026-11-27" })
        #expect(reconciled27.steps == 7800)
        #expect(reconciled27.nutrition?.source == .fitatuImport)
        #expect(reconciled27.nutrition?.caloriesKcal == 2250)

        let reconciled28 = try #require(mergedTwice.first { $0.id == "2026-11-28" })
        #expect(reconciled28.workouts.count == 1)
        #expect(reconciled28.nutrition?.source == .fitatuViaHealthKit)
        #expect(reconciled28.nutrition?.caloriesKcal == 2410)
    }

    private func makeSnapshot(
        id: String,
        day: Date,
        steps: Int,
        calories: Int,
        source: DataSourceKind,
        workouts: [WorkoutSession] = []
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: day,
            steps: steps,
            activeEnergyKcal: 500,
            nutrition: DailyNutrition(
                caloriesKcal: calories,
                proteinGrams: 150,
                carbsGrams: 220,
                fatGrams: 70,
                targetCaloriesKcal: 2300,
                targetProteinGrams: 160,
                source: source
            ),
            workouts: workouts
        )
    }

    @Test("AC-3: Property invariant - repeated Fitatu CSV import is deterministic and merger-idempotent")
    func repeatedImportPropertyInvariant() throws {
        let parser = FitatuCSVParser()
        let merger = HealthSnapshotMerger()

        try checkProperty(
            "Fitatu CSV parser determinism and merger idempotency",
            trials: 60,
            seed: 2701,
            generate: { rng in
                let useSemicolon = rng.nextBool()
                let delim = useSemicolon ? ";" : ","
                let header = useSemicolon
                    ? "Data;Posiłek;Kalorie;Białko;Węglowodany;Tłuszcze"
                    : "date,meal,kcal,protein,carbs,fat"
                let rows = (0 ..< rng.nextInt(in: 1 ... 8)).map { _ in
                    let day = rng.nextInt(in: 1 ... 5)
                    let dayStr = useSemicolon ? "0\(day).11.2026" : "2026-11-0\(day)"
                    let kcal = rng.nextInt(in: 100 ... 900)
                    let protein = "\(rng.nextInt(in: 5 ... 60))\(useSemicolon ? "," : ".")5"
                    let carbs = "\(rng.nextInt(in: 0 ... 100))"
                    let fat = "\(rng.nextInt(in: 0 ... 40))"
                    return [dayStr, "Meal", "\(kcal)", protein, carbs, fat].joined(separator: delim)
                }
                return ([header] + rows).joined(separator: "\n")
            },
            predicate: { csv in
                do {
                    let first = try parser.parse(csv)
                    let second = try parser.parse(csv)
                    let allTagged = first.days.allSatisfy { $0.nutrition.source == .fitatuImport }
                    let mergedOnce = merger.merge(first.days.map { $0.asDailyHealthSnapshot() })
                    let mergedTwice = merger
                        .merge(mergedOnce + second.days.map { $0.asDailyHealthSnapshot() })
                    return first == second && allTagged && mergedOnce == mergedTwice
                } catch {
                    return false
                }
            }
        )
    }
}
