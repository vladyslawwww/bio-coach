import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Steps that repeat every few days")
struct RoutineCadenceTests {
    @Test("Midnight DST cadence in Sao Paulo turns due after exact 14 days")
    func midnightDSTCadenceSaoPaulo() throws {
        var spCal = Calendar(identifier: .gregorian)
        spCal.timeZone = TimeZone(identifier: "America/Sao_Paulo") ?? .current
        let nov4 = try #require(spCal.date(from: DateComponents(year: 2018, month: 11, day: 4, hour: 12)))
        let nov18 = try #require(spCal.date(from: DateComponents(year: 2018, month: 11, day: 18, hour: 12)))
        let tapeID = UUID()
        let checkIn = try MeasurementCheckIn(
            id: tapeID,
            scheduledAt: nov4,
            readings: [
                BodyMeasurementReading(
                    checkInID: tapeID,
                    kind: .waist,
                    value: 81,
                    recordedAt: nov4,
                    source: .manualEntry
                ),
            ]
        )
        let evalNov18 = try DailyRoutineEvaluator.evaluate(
            archive: DailyRoutineArchive(config: DailyRoutineConfig.standard.updatingItem(
                id: RoutineItemKind.bodyMeasurements.rawValue, isEnabled: true
            )),
            input: HistoricalAnalytics3DEngine.Input.fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
                now: nov18,
                calendar: spCal
            )
        )
        #expect(evalNov18.items.first { $0.item.kind == .bodyMeasurements }?.status == .due)
    }
}
