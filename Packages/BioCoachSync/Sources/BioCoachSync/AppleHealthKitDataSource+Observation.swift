#if canImport(HealthKit) && os(iOS)
    import HealthKit
    import OSLog

    public extension AppleHealthKitDataSource {
        /// Registers observers synchronously during app launch so iOS can deliver queued updates.
        nonisolated func observeAppHealthChanges(
            _ refresh: @escaping @MainActor @Sendable (_ bodyMassOnly: Bool) async -> Void
        ) -> @Sendable () -> Void {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else { return {} }
            let queries = Self.readTypes.compactMap { type -> HKObserverQuery? in
                guard let type = type as? HKSampleType else { return nil }
                let bodyMassOnly = type == HKQuantityType(.bodyMass)
                return HKObserverQuery(sampleType: type, predicate: nil) { _, complete, error in
                    guard error == nil else {
                        complete()
                        return
                    }
                    // HealthKit supplies this asynchronous acknowledgement once per delivery.
                    nonisolated(unsafe) let acknowledge = complete
                    Task { @MainActor in
                        await refresh(bodyMassOnly)
                        acknowledge()
                    }
                }
            }
            for query in queries {
                store.execute(query)
            }
            return {
                for query in queries {
                    store.stop(query)
                }
            }
        }

        func setAppHealthBackgroundDelivery(enabled: Bool) async {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else { return }
            for type in Self.readTypes {
                guard !Task.isCancelled else { return }
                do {
                    if enabled {
                        try await store.enableBackgroundDelivery(for: type, frequency: .immediate)
                    } else {
                        try await store.disableBackgroundDelivery(for: type)
                    }
                } catch {
                    Logger(subsystem: "dev.biocoach.ios", category: "HealthKit")
                        .notice(
                            "Could not change background delivery for \(type.identifier, privacy: .public)."
                        )
                }
            }
        }
    }
#endif
