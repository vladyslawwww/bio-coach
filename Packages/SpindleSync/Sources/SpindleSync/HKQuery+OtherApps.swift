#if canImport(HealthKit)
    import HealthKit

    extension HKQuery {
        /// Leaves out what Spindle wrote. Those records come from its own logs, and reading the copies back
        /// would count them twice.
        static func predicateForOtherApps(from start: Date, to end: Date) -> NSPredicate {
            NSCompoundPredicate(andPredicateWithSubpredicates: [
                predicateForSamples(withStart: start, end: end, options: .strictStartDate),
                NSCompoundPredicate(notPredicateWithSubpredicate: predicateForObjects(from: HKSource
                        .default())),
            ])
        }
    }
#endif
