import Foundation

extension CoachIntakeParser {
    static func parsedDate(
        in text: String,
        locale: Locale,
        now: Date
    ) -> (date: Date, needsClarification: Bool) {
        let calendar = Calendar(identifier: .gregorian)
        if text.contains("yesterday") || text.contains("ieri") || text.contains("last night") {
            return (calendar.date(byAdding: .day, value: -1, to: now) ?? now, false)
        }
        if text.contains("today") || text.contains("oggi") {
            return (now, false)
        }
        if text.contains("tomorrow") || text.contains("domani") {
            return (calendar.date(byAdding: .day, value: 1, to: now) ?? now, false)
        }
        let hasDateCue = text.contains(" on ") || text.contains(" il ") || text.contains("last ") || text
            .contains("next ")
        guard hasDateCue else { return (now, false) }
        guard let range = text.range(
            of: #"\b(?:[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}|[0-9]{1,4}[./-][0-9]{1,2}[./-][0-9]{2,4})\b"#,
            options: .regularExpression
        ) else {
            return (now, true)
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = .current
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        if String(text[range]).count == 10, String(text[range]).contains("-") {
            formatter.dateFormat = "yyyy-MM-dd"
        }
        guard let date = formatter.date(from: String(text[range])) else { return (now, true) }
        return (date, false)
    }
}
