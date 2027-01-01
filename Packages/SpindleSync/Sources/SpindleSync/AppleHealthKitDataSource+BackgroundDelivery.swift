#if canImport(HealthKit) && os(iOS)
    import HealthKit
    import OSLog

    public extension AppleHealthKitDataSource {
        func setAppHealthBackgroundDelivery(enabled: Bool) async {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else { return }
            for type in Self.readTypes {
                guard !Task.isCancelled else { return }
                await Self.updateBackgroundDelivery(for: type, enabled: enabled, in: store)
            }
        }

        private static func updateBackgroundDelivery(
            for type: HKObjectType,
            enabled: Bool,
            in store: HKHealthStore
        ) async {
            do {
                if enabled {
                    try await store.enableBackgroundDelivery(for: type, frequency: .immediate)
                } else {
                    try await store.disableBackgroundDelivery(for: type)
                }
            } catch {
                Logger(subsystem: "io.github.vladyslawwww.spindle", category: "HealthKit")
                    .notice(
                        "Could not change background delivery for \(type.identifier, privacy: .public)."
                    )
            }
        }
    }
#endif
