import Foundation

/// Fitatu keeps the meal but not the time, so each meal gets its usual hour.
struct FitatuMealClock {
    private static let months = [
        "sty", "lut", "mar", "kwi", "maj", "cze", "lip", "sie", "wrz", "paź", "lis", "gru",
    ]
    private static let meals: [String: DateComponents] = [
        "Śniadanie": DateComponents(hour: 8), "II śniadanie": DateComponents(hour: 10, minute: 30),
        "Lunch": DateComponents(hour: 12, minute: 30), "Obiad": DateComponents(hour: 15),
        "Przekąska": DateComponents(hour: 17), "Kolacja": DateComponents(hour: 19),
    ]

    private let calendar: Calendar
    private var day: DateComponents?
    private var meal = DateComponents(hour: 12)
    private var itemsInMeal = 0

    init(calendar: Calendar) {
        self.calendar = calendar
    }

    mutating func read(date: String, meal name: String) {
        if !date.isEmpty {
            day = Self.day(date)
        }
        if !name.isEmpty {
            meal = Self.meals[name] ?? DateComponents(hour: 12)
            itemsInMeal = 0
        }
    }

    /// One second apart, so a meal keeps its order.
    mutating func next() -> Date? {
        guard var moment = day else { return nil }
        moment.hour = meal.hour
        moment.minute = meal.minute ?? 0
        moment.second = itemsInMeal
        itemsInMeal += 1
        return calendar.date(from: moment)
    }

    /// Reads "Niedziela 7 cze 2026".
    private static func day(_ text: String) -> DateComponents? {
        let parts = text.split(separator: " ").suffix(3).map(String.init)
        guard
            parts.count == 3, let day = Int(parts[0]), (1 ... 31).contains(day),
            let month = months.firstIndex(of: String(parts[1].lowercased().prefix(3))),
            let year = Int(parts[2])
        else { return nil }
        return DateComponents(year: year, month: month + 1, day: day)
    }
}
