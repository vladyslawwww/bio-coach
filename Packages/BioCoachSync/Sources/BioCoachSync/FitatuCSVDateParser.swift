import Foundation

private struct FitatuYearMonthDay {
    let year: Int
    let month: Int
    let day: Int
}

enum FitatuCSVDateParser {
    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()

    static func parse(_ raw: String) -> (id: String, day: Date)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        let parts = splitDateAndOptionalTime(trimmed)
        guard parts.time.map(isValidTimeSuffix) ?? true, let ymd = parseYearMonthDay(parts.date) else {
            return nil
        }
        return buildValidatedDate(ymd)
    }

    private static func splitDateAndOptionalTime(_ text: String) -> (date: String, time: String?) {
        guard let splitIdx = text.firstIndex(where: { $0 == " " || $0 == "T" || $0 == "t" }) else {
            return (text, nil)
        }
        let datePart = String(text[..<splitIdx])
        let timePart = String(text[text.index(after: splitIdx)...])
            .trimmingCharacters(in: .whitespaces)
        return (datePart, timePart.isEmpty ? nil : timePart)
    }

    private static func isValidTimeSuffix(_ text: String) -> Bool {
        let pattern = #"^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d+)?)?(Z|[+-]([01]\d|2[0-3]):?[0-5]\d)?$"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func parseYearMonthDay(_ datePart: String) -> FitatuYearMonthDay? {
        if datePart.contains("-") {
            return parseTriple(datePart, separator: "-", allowDayFirst: true)
        }
        if datePart.contains(".") {
            return parseDayFirstTriple(datePart, separator: ".")
        }
        if datePart.contains("/") {
            return parseTriple(datePart, separator: "/", allowDayFirst: false)
        }
        return nil
    }

    private static func parseTriple(
        _ text: String,
        separator: Character,
        allowDayFirst: Bool
    ) -> FitatuYearMonthDay? {
        let segments = text.split(separator: separator, omittingEmptySubsequences: false).map(String.init)
        guard segments.count == 3, segments.allSatisfy(FitatuCSVNumberParser.isAsciiDigits) else {
            return nil
        }
        if segments[0].count == 4 {
            return decodeYMD(year: segments[0], month: segments[1], day: segments[2])
        }
        guard allowDayFirst, segments[2].count == 4 else {
            return nil
        }
        return decodeYMD(year: segments[2], month: segments[1], day: segments[0])
    }

    private static func parseDayFirstTriple(
        _ text: String,
        separator: Character
    ) -> FitatuYearMonthDay? {
        let segments = text.split(separator: separator, omittingEmptySubsequences: false).map(String.init)
        guard
            segments.count == 3,
            segments[2].count == 4,
            segments.allSatisfy(FitatuCSVNumberParser.isAsciiDigits)
        else {
            return nil
        }
        return decodeYMD(year: segments[2], month: segments[1], day: segments[0])
    }

    private static func decodeYMD(year: String, month: String, day: String) -> FitatuYearMonthDay? {
        guard
            (1 ... 2).contains(month.count),
            (1 ... 2).contains(day.count),
            let yearVal = Int(year),
            let monthVal = Int(month),
            let dayVal = Int(day),
            (1970 ... 2100).contains(yearVal),
            (1 ... 12).contains(monthVal),
            (1 ... 31).contains(dayVal)
        else {
            return nil
        }
        return FitatuYearMonthDay(year: yearVal, month: monthVal, day: dayVal)
    }

    private static func buildValidatedDate(_ ymd: FitatuYearMonthDay) -> (id: String, day: Date)? {
        var comps = DateComponents()
        comps.calendar = utcCalendar
        comps.timeZone = utcCalendar.timeZone
        comps.year = ymd.year
        comps.month = ymd.month
        comps.day = ymd.day
        comps.hour = 0
        comps.minute = 0
        comps.second = 0

        guard let date = utcCalendar.date(from: comps) else {
            return nil
        }
        let verified = utcCalendar.dateComponents([.year, .month, .day], from: date)
        guard verified.year == ymd.year, verified.month == ymd.month, verified.day == ymd.day else {
            return nil
        }
        let monthStr = ymd.month < 10 ? "0\(ymd.month)" : "\(ymd.month)"
        let dayStr = ymd.day < 10 ? "0\(ymd.day)" : "\(ymd.day)"
        return ("\(ymd.year)-\(monthStr)-\(dayStr)", date)
    }
}
