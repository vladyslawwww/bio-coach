import Foundation
import SpindleDomain
import SpindleSync

extension MeasurementCheckInStore {
    func syncWeighIns(
        from source: any HealthDataSourceProtocol,
        through now: Date,
        canImport: @MainActor () -> Bool = { true }
    ) async {
        do {
            let samples = try await source.fetchBodyMass(from: .distantPast, to: now)
            try Task.checkCancellation()
            guard canImport() else { return }
            if try await repository.importBodyMass(samples) {
                await refresh()
            }
        } catch is CancellationError {
            return
        } catch {
            status = "Could not sync weigh-ins from Apple Health."
        }
    }
}
