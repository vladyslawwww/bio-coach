import Foundation
import SpindleDomain

extension Double {
    /// "63", "1.5". Never more digits than a kitchen scale shows.
    var foodAmount: String {
        formatted(.number.precision(.fractionLength(0 ... 1)))
    }

    /// For a text field that `foodNumber` reads back.
    var foodInput: String {
        formatted(.number.grouping(.never).precision(.fractionLength(0 ... 2)))
    }
}

extension String {
    /// A typed number with a comma or a point.
    var foodNumber: Double? {
        let value = Double(trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        return value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    /// An amount someone can eat or cook at once.
    func foodAmount(in unit: FoodUnit) -> Double? {
        foodNumber.flatMap { $0 > 0 && $0 <= unit.mostAtOnce ? $0 : nil }
    }
}

extension FoodUnit {
    /// More is a wrong digit or unit.
    var mostAtOnce: Double {
        self == .servings ? 100 : 10000
    }
}

extension Calendar {
    /// When to log food on a day: now on today, and the same time of day on a day filled in later.
    func foodTime(on day: Date, now: Date) -> Date {
        guard !isDate(day, inSameDayAs: now) else { return now }
        let time = dateComponents([.hour, .minute, .second], from: now)
        return date(
            bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: time.second ?? 0, of: day
        ) ?? day
    }
}
