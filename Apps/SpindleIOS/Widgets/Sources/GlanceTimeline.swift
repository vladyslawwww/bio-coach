import SpindleDomain
import WidgetKit

struct GlanceEntry: TimelineEntry {
    let date: Date
    /// `nil` until the app has been opened, or after two days without it.
    let day: TodayGlance?

    var steps: [TodayGlance.Step] {
        day?.steps(at: date) ?? []
    }

    var moment: String {
        day?.slotStarts.last { $0.date <= date }?.slot.moment ?? "today"
    }
}

/// Moves on by itself when a part of the day begins, today and tomorrow.
struct GlanceTimeline: TimelineProvider {
    func placeholder(in _: Context) -> GlanceEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        let day = TodayGlanceFile.shared.day(.now, calendar: .current)
        completion(day == nil && context.isPreview ? .sample : GlanceEntry(date: .now, day: day))
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let days = TodayGlanceFile.shared.load()
        let starts = days.flatMap(\.slotStarts).map(\.date).filter { $0 > now }
        let end = starts.max().flatMap { calendar.dateInterval(of: .day, for: $0)?.end }
        let dates = [now] + starts + (end.map { [$0] } ?? [])
        let entries = dates.map { date in
            let id = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
            return GlanceEntry(date: date, day: days.first { $0.dayID == id })
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

extension GlanceEntry {
    /// Shown in the widget picker, never as the user's own day.
    static var sample: Self {
        Self(date: .now, day: TodayGlance(
            dayID: "sample",
            isPaused: false,
            steps: [
                .init(
                    id: "stack",
                    title: "Evening stack",
                    detail: "0/2 taken",
                    kind: .eveningSupplements,
                    slot: .evening,
                    finishesWithTap: true
                ),
                .init(
                    id: "mood",
                    title: "Mood & energy",
                    detail: "Quick 1-tap mood check",
                    kind: .moodEnergyCheckIn,
                    slot: .evening,
                    finishesWithTap: false
                ),
            ],
            goals: [
                .init(pillar: .physique, progress: 1, reading: "142 g protein"),
                .init(pillar: .longevity, progress: 0.6, reading: "5,120 steps"),
                .init(pillar: .strength, progress: 1, reading: "12 working sets"),
                .init(pillar: .consistency, progress: 1, reading: "4 habits logged"),
                .init(pillar: .readiness, progress: nil, reading: "Starts with a check-in"),
            ],
            water: .init(loggedMillilitres: 750, routine: .standard),
            slotStarts: [.init(slot: .evening, date: .distantPast)]
        ))
    }
}
