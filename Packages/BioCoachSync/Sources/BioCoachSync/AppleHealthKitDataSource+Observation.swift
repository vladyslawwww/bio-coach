#if canImport(HealthKit) && os(iOS)
    import HealthKit

    public extension AppleHealthKitDataSource {
        /// Registers observers synchronously during app launch so iOS can deliver queued updates.
        nonisolated func observeAppHealthChanges(
            _ refresh: @escaping @MainActor @Sendable (_ bodyMassOnly: Bool) async -> Void
        ) -> @Sendable () -> Void {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else { return {} }
            let queries = Self.readTypes.compactMap { Self.makeObserverQuery(for: $0, refresh: refresh) }
            for query in queries {
                store.execute(query)
            }
            return {
                for query in queries {
                    store.stop(query)
                }
            }
        }
    }

    private extension AppleHealthKitDataSource {
        nonisolated static func makeObserverQuery(
            for objectType: HKObjectType,
            refresh: @escaping @MainActor @Sendable (_ bodyMassOnly: Bool) async -> Void
        ) -> HKObserverQuery? {
            guard let type = objectType as? HKSampleType else { return nil }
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
    }
#endif
