import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Weigh-in cadence")
struct WeighInCadenceTests {
    private static func status(twoDaysAfter kind: BodyMeasurementKind, value: Double) throws
        -> RoutineItemStatus?
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let logged = Date(timeIntervalSince1970: 1_775_030_400)
        let checkInID = UUID()
        let checkIn = try MeasurementCheckIn(
            id: checkInID,
            scheduledAt: logged,
            readings: [
                BodyMeasurementReading(
                    checkInID: checkInID,
                    kind: kind,
                    value: value,
                    recordedAt: logged,
                    source: .manualEntry
                ),
            ]
        )
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
            now: logged.addingTimeInterval(2 * 86400),
            calendar: calendar
        )
        let archive = try DailyRoutineArchive(
            config: DailyRoutineConfig.standard.updatingItem(
                id: RoutineItemKind.weighIn.rawValue,
                cadenceDays: 7
            )
        )
        let items = DailyRoutineEvaluator.evaluate(archive: archive, input: input).items
        return items.first { $0.item.kind == .weighIn }?.status
    }

    @Test("Only a logged weight counts as the last weigh-in")
    func lastWeighIn() throws {
        #expect(try Self.status(twoDaysAfter: .weight, value: 81.2) == .notDueYet(daysUntilDue: 5))
        #expect(try Self.status(twoDaysAfter: .waist, value: 82) == .due)
    }
}
