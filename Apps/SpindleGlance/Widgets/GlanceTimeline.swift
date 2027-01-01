import SpindleDomain
import WidgetKit

struct GlanceEntry: TimelineEntry {
    let date: Date
    /// `nil` until the app has been opened, or after two days without it.
    let day: TodayGlance?
    /// Kept when the days run out, so the colours someone chose stay.
    var look = SkyLook.day

    var steps: [TodayGlance.Step] {
        day?.steps(at: date) ?? []
    }

    var next: NextStep {
        day?.next(at: date) ?? NextStep(
            action: .rest, headline: "Open Spindle.", detail: "Then your day shows up here.", pillar: nil
        )
    }

    /// Everything after the step the headline is about.
    var thenText: String? {
        let titles = steps.dropFirst().map(\.title)
        return titles.isEmpty ? nil : "Then \(titles.formatted(.list(type: .and)))"
    }
}

/// Moves on by itself when a part of the day begins or the light changes, today and tomorrow.
struct GlanceTimeline: TimelineProvider {
    func placeholder(in _: Context) -> GlanceEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        let day = TodayGlanceFile.shared.day(.now, calendar: .current)
        let look = TodayGlanceFile.shared.load().last?.look ?? .day
        completion(day == nil && context.isPreview ? .sample : GlanceEntry(date: .now, day: day, look: look))
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let days = TodayGlanceFile.shared.load()
        let today = calendar.startOfDay(for: now)
        // One day longer than the data, so the sky goes on when the app has not been opened.
        let lastDay = max(1, days.count)
        let daysAhead = (0 ... lastDay).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let light = daysAhead.flatMap { [$0] + Daylight.changes(on: $0, calendar: calendar) }
        let later = Set(days.flatMap(\.slotStarts).map(\.date) + light).filter { $0 > now }
        let entries = ([now] + later.sorted()).map { date in
            let id = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
            return GlanceEntry(
                date: date, day: days.first { $0.dayID == id }, look: days.last?.look ?? .day
            )
        }
        completion(Timeline(entries: entries, policy: .atEnd))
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
                .init(pillar: .food, progress: 1, reading: "142 g protein"),
                .init(pillar: .movement, progress: 0.6, reading: "5,120 steps"),
                .init(pillar: .strength, progress: 1, reading: "12 working sets"),
                .init(pillar: .mind, progress: nil, reading: "Starts with a check-in"),
                .init(pillar: .sleep, progress: 1, reading: "7.6 h sleep"),
            ],
            water: .init(loggedMillilitres: 750, routine: .standard),
            slotStarts: [.init(slot: .evening, date: .distantPast)]
        ))
    }
}
