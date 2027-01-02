import Foundation
import SpindleDomain
import SpindleSync
import SwiftUI
import WidgetKit

/// The day on the wrist. A tap shows at once and reaches the iPhone when it can.
@MainActor
@Observable
final class WatchDayStore {
    private(set) var day = WatchDay()
    var couldNotSave = false
    private let file: URL
    private let glances: TodayGlanceFile
    private let send: @Sendable (WatchAction) async throws -> Void

    init(
        file: URL,
        glances: TodayGlanceFile,
        send: @escaping @Sendable (WatchAction) async throws -> Void
    ) {
        self.file = file
        self.glances = glances
        self.send = send
        do {
            day = try PropertyListDecoder().decode(WatchDay.self, from: Data(contentsOf: file))
        } catch {
            // First launch. The iPhone sends the day.
        }
    }

    func today(at date: Date) -> TodayGlance? {
        let id = DailyHealthSnapshot.dayIdentifier(for: date, calendar: .current)
        return day.days.first { $0.dayID == id }
    }

    func receive(_ handoff: WatchHandoff) {
        day.receive(handoff)
        save()
    }

    func perform(_ action: SurfaceAction, at now: Date = .now) async {
        let tap = WatchAction(action: action, date: now)
        day.add(tap)
        save()
        await deliver(tap)
    }

    /// The iPhone counts each tap once, so sending one again is safe.
    func sendWaiting() async {
        for tap in day.waiting {
            await deliver(tap)
        }
    }

    private func deliver(_ tap: WatchAction) async {
        do {
            try await send(tap)
        } catch {
            // Stays in `waiting` and goes out at the next launch or connection.
            return
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try PropertyListEncoder().encode(day).write(to: file, options: .atomic)
            if try glances.save(day.days) {
                WidgetCenter.shared.reloadAllTimelines()
            }
            couldNotSave = false
        } catch {
            couldNotSave = true
        }
    }
}
