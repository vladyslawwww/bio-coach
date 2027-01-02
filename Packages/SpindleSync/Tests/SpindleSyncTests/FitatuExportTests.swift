import Foundation
import SpindleDomain
import SpindleSync
import Testing

private let warsaw: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Warsaw") ?? .gmt
    return calendar
}()

/// A made-up export in Fitatu's layout.
private func sample() throws -> Data {
    let file = try #require(Bundle.module.url(
        forResource: "fitatu-export", withExtension: "xls", subdirectory: "Fixtures"
    ))
    return try Data(contentsOf: file)
}

private func sampleWithoutOneItem() throws -> Data {
    var data = try sample()
    try data.replaceSubrange(#require(data.range(of: Data("251.25".utf8))), with: Data("1.0e99".utf8))
    return data
}

private func date(_ month: Int, _ day: Int, _ hour: Int, second: Int = 0) -> Date? {
    warsaw.date(from: DateComponents(
        year: 2026, month: month, day: day, hour: hour, minute: 0, second: second
    ))
}

@Test("Each item keeps its own numbers, amount and meal")
func readsItems() throws {
    let export = try FitatuExport(workbook: sample(), known: [], calendar: warsaw)
    #expect(export.entries.count == 156)
    #expect(export.skippedItems == 3, "No numbers, no amount, and an impossible date")

    let bread = export.entries[0]
    #expect(bread.foodName == "Chleb próbny")
    #expect(bread.amount == 50)
    #expect(bread.facts.energyKcal == 125)
    #expect(
        bread.facts.nutrients == [.fiber: 3, .salt: 0.5, .vitaminD: 0],
        "Blank means unknown, 0 means none"
    )
    #expect(bread.loggedAt == date(2, 2, 8))
    #expect(bread.source == .fitatuImport)
    #expect(bread.diaryDay == "2026-02-02")

    let eggs = export.entries[1]
    #expect(eggs.amount == 120)
    #expect(eggs.facts.nutrients[.salt] == 0.4, "Stated salt wins over sodium")
    #expect(eggs.loggedAt == date(2, 2, 8, second: 1))
    #expect(export.entries[2].unit == .milliliters)
    #expect(export.entries[2].loggedAt == date(2, 2, 19))
    #expect(export.entries[3].unit == .servings)
    #expect(export.entries[3].amount == 1)
    #expect(export.entries[4].unit == .servings, "A weight of 0 is no weight")
    #expect(export.entries[5].amount == 100.5)
    #expect(export.entries[5].loggedAt == date(10, 3, 15))
}

@Test("Foods are listed once, per 100 g, with their piece weight")
func collectsFoods() throws {
    let export = try FitatuExport(workbook: sample(), known: [], calendar: warsaw)
    #expect(export.foods.count == 155)
    #expect(Set(export.entries.map(\.foodID)) == Set(export.foods.map(\.id)))
    let bread = try #require(export.foods.first)
    #expect(bread.facts.energyKcal == 250)
    #expect(bread.portions.isEmpty)
    #expect(bread.origin == .fitatuImport)
    #expect(try export.foods[1].portions == [FoodPortion(name: "sztuka", amount: 60)])
    #expect(export.foods[3].facts.energyKcal == 600)
}

@Test("Text that runs over several records is read whole")
func readsLongSharedText() throws {
    let names = try FitatuExport(workbook: sample(), known: [], calendar: warsaw).foods.map(\.name)
    for index in [1, 2, 74, 148, 149] {
        let tail = String(repeating: "bardzo długa nazwa ", count: 1 + index % 4).dropLast()
        #expect(names.contains("Zażółć gęślą jaźń próba numer \(String(format: "%03d", index)), \(tail)"))
    }
}

@Test("A food already on the phone is used, not added again or changed")
func keepsKnownFoods() throws {
    let known = try FitatuExport(workbook: sample(), known: [], calendar: warsaw).foods
    let again = try FitatuExport(workbook: sample(), known: known, calendar: warsaw)
    #expect(again.foods.isEmpty)
    #expect(again.entries.map(\.foodID).prefix(4) == known.map(\.id).prefix(4))
}

@Test("The same days in two files count once")
func overlappingFiles() throws {
    let first = try FitatuExport(workbook: sample(), known: [], calendar: warsaw)
    var merged = FitatuExport.empty
    merged.append(first)
    try merged.append(FitatuExport(workbook: sample(), known: first.foods, calendar: warsaw))
    #expect(merged.entries.count == first.entries.count)
    let partDay = try FitatuExport(
        workbook: sampleWithoutOneItem(), known: first.foods, calendar: warsaw
    )
    merged.append(partDay)
    #expect(merged.entries.count == first.entries.count, "A file with less of a day does not shrink it")
    #expect(merged.foods == first.foods)
}

@Test("Other files and damaged exports are refused, never read halfway")
func refusesOtherFiles() throws {
    let whole = try sample()
    let broken = [Data(), Data("Data;kcal".utf8), whole.prefix(600), whole.prefix(whole.count / 2)]
    for data in broken {
        #expect(throws: FitatuExportError.unreadable) {
            try FitatuExport(workbook: data, known: [], calendar: warsaw)
        }
    }
}

@Test("A sheet cut off between two cells is refused, not read as complete")
func refusesCutSheet() throws {
    var data = try sample()
    let workbook = Data("Workbook".utf8.flatMap { [$0, 0] })
    let name = try #require(data.range(of: workbook))
    let sector = (0 ..< 4).reduce(0) { $0 | Int(data[name.lowerBound + 116 + $1]) << (8 * $1) }
    let end = try #require(data.range(of: Data([0x0A, 0, 0, 0]), options: .backwards)).lowerBound
    let size = end - (sector + 1) * 512
    for index in 0 ..< 4 {
        data[name.lowerBound + 120 + index] = UInt8(size >> (8 * index) & 0xFF)
    }
    #expect(throws: FitatuExportError.unreadable) {
        try FitatuExport(workbook: data, known: [], calendar: warsaw)
    }
}

@Test("A date that does not exist is left out, not moved to another day")
func skipsImpossibleDate() throws {
    func text(_ value: String) throws -> Data {
        try #require(value.data(using: .utf16LittleEndian))
    }
    let whole = try FitatuExport(workbook: sample(), known: [], calendar: warsaw)
    let onFirstDay = whole.entries.count { $0.diaryDay == "2026-02-02" }
    var data = try sample()
    try data.replaceSubrange(#require(data.range(of: text("k 2 lut 2026"))), with: text(" 31 lut 2026"))
    let export = try FitatuExport(workbook: data, known: [], calendar: warsaw)
    #expect(onFirstDay > 0)
    #expect(export.entries.count == whole.entries.count - onFirstDay)
    #expect(export.skippedItems == whole.skippedItems + onFirstDay)
}

@Test("An amount that is not a number leaves its food alone")
func skipsInfiniteAmount() throws {
    var data = try sample()
    try data.replaceSubrange(#require(data.range(of: Data("50x g".utf8))), with: Data("infxg".utf8))
    let export = try FitatuExport(workbook: data, known: [], calendar: warsaw)
    #expect(export.skippedItems > 0)
    #expect(export.foods.allSatisfy { $0.facts.energyKcal > 0 })
}

@Test("A phone with another calendar or time zone reads the same diary days", arguments: [
    Calendar.Identifier.buddhist, .japanese, .gregorian,
])
func readsGregorianDates(identifier: Calendar.Identifier) throws {
    var phone = Calendar(identifier: identifier)
    phone.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
    let expected = try FitatuExport(workbook: sample(), known: [], calendar: warsaw)
    let here = try FitatuExport(workbook: sample(), known: [], calendar: phone)
    #expect(here.entries.map(\.loggedAt) == expected.entries.map(\.loggedAt))
    phone.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let away = try FitatuExport(workbook: sample(), known: [], calendar: phone)
    #expect(away.entries.map(\.diaryDay) == expected.entries.map(\.diaryDay))
}

@Test("An item whose numbers cannot be true is left out, and the rest is read", arguments: [
    "1.0e99", "9.9e12",
])
func skipsImpossibleNumbers(energy: String) throws {
    var data = try sample()
    try data.replaceSubrange(#require(data.range(of: Data("251.25".utf8))), with: Data(energy.utf8))
    let export = try FitatuExport(workbook: data, known: [], calendar: warsaw)
    #expect(export.entries.count == 155)
    #expect(export.skippedItems == 4)
}

@Test("A stray cell far away does not fill the space before it")
func readsDistantCell() throws {
    var data = try sample()
    let cell = try #require(data.range(of: Data([0xFD, 0, 10, 0]), options: .backwards))
    data.replaceSubrange(cell.upperBound ..< cell.upperBound + 4, with: [0xFF, 0xFF, 0xFF, 0])
    let export = try FitatuExport(workbook: data, known: [], calendar: warsaw)
    #expect(export.entries.count == 155, "The item that lost its cell is left out")
}

@Test("A file with flipped bytes never crashes the app", arguments: 0 ..< 40)
func survivesCorruption(seed: Int) throws {
    var data = try sample()
    for step in 0 ..< 12 {
        data[(seed * 7919 + step * 104_729) % data.count] = UInt8((seed * 31 + step * 17) % 256)
        data[(seed * 13 + step * 37) % 2048] = UInt8((seed + step * 91) % 256)
    }
    do {
        _ = try FitatuExport(workbook: data, known: [], calendar: warsaw)
    } catch {
        #expect(error is FitatuExportError)
    }
}
