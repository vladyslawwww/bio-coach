import BioCoachDomain
import Foundation

extension HealthKitSleepQuery {
    static func preferredStageSource(_ samples: [SleepSampleInterval]) -> [SleepSampleInterval] {
        let detail = samples.filter { [.asleepCore, .asleepDeep, .asleepREM, .awake].contains($0.stage) }
        let bySource = Dictionary(grouping: detail) { $0.sourceBundle ?? "" }
        return bySource.min { lhs, rhs in
            if lhs.value.count == rhs.value.count {
                return lhs.key < rhs.key
            }
            return lhs.value.count > rhs.value.count
        }?.value ?? []
    }

    static func stageTotals(
        _ samples: [SleepSampleInterval], within window: (start: Date, end: Date)
    ) -> SleepStageTotals? {
        let staged = preferredStageSource(samples)
        guard !staged.isEmpty else { return nil }
        func minutes(_ stage: SleepStageKind) -> Double {
            let clipped = staged.filter { $0.stage == stage }.compactMap { item -> (
                start: Date,
                end: Date
            )? in
                let start = max(window.start, item.startDate)
                let end = min(window.end, item.endDate)
                return start < end ? (start, end) : nil
            }
            return mergeOverlappingIntervals(clipped)
                .reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / 60 }
        }
        return .init(
            coreMinutes: minutes(.asleepCore),
            deepMinutes: minutes(.asleepDeep),
            remMinutes: minutes(.asleepREM),
            awakeMinutes: minutes(.awake)
        )
    }
}
