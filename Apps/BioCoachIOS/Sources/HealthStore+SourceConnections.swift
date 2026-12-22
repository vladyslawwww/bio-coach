import BioCoachSync

extension HealthStore {
    func isConnected(_ source: HealthSource) -> Bool {
        sourceConnections.isConnected(source)
    }

    func isDisconnected(_ source: HealthSource) -> Bool {
        sourceConnections.isDisconnected(source)
    }

    func retainedCount(for source: HealthSource) -> Int {
        switch source {
        case .appleHealth:
            importedByDayId.count
        case .fitatu:
            csvSnapshots.count + fitatuHealthKitByDayId.count
        }
    }
}
