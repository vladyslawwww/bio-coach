import BioCoachPersistence
import BioCoachSync
import UIKit
import UserNotifications

@MainActor
final class AppleHealthAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let scenario = AppLaunchScenario.current()

    lazy var health: HealthStore = {
        #if DEBUG
            if let scenario {
                return HealthStore.makeForScenario(scenario)
            }
        #endif
        return HealthStore.makeLive()
    }()

    lazy var measurements = MeasurementCheckInStore(
        repository: scenario == nil ? .local : MeasurementCheckInRepository(file: nil),
        healthSource: health.dataSource
    )

    private var stopObservingHealth: (@Sendable () -> Void)?
    private var isRefreshing = false
    private var pendingCompletions: [CheckedContinuation<Void, Never>] = []
    private var pendingSnapshots = false
    private var pendingWeighIns = false

    func application(
        _: UIApplication,
        didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        startObservingHealth()
        return true
    }

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.identifier
        await MainActor.run {
            guard let route = RoutineNotificationScheduler.destination(for: identifier) else { return }
            UserDefaults.standard.set(route, forKey: RoutineNotificationScheduler.routeKey)
        }
    }

    private func startObservingHealth() {
        stopObservingHealth?()
        stopObservingHealth = (health.dataSource as? AppleHealthKitDataSource)?
            .observeAppHealthChanges { [weak self] bodyMassOnly in
                await self?.refreshAppleHealth(snapshots: !bodyMassOnly, weighIns: bodyMassOnly)
            }
    }

    func updateHealthObservation(enabled: Bool) async {
        if enabled {
            // Restart observers that may have been rejected before initial authorization.
            startObservingHealth()
        } else {
            stopObservingHealth?()
            stopObservingHealth = nil
        }
        await (health.dataSource as? AppleHealthKitDataSource)?
            .setAppHealthBackgroundDelivery(enabled: enabled)
    }

    /// Keep a refresh in flight and drain updates that arrived while its queries were running.
    func refreshAppleHealth(snapshots: Bool = true, weighIns: Bool = true) async {
        guard health.dataSource is AppleHealthKitDataSource else { return }
        pendingSnapshots = pendingSnapshots || snapshots
        pendingWeighIns = pendingWeighIns || weighIns
        await withCheckedContinuation { completion in
            pendingCompletions.append(completion)
            guard !isRefreshing else { return }
            isRefreshing = true
            Task { await drainAppleHealthUpdates() }
        }
    }

    private func drainAppleHealthUpdates() async {
        await health.loadOnAppear()
        while !pendingCompletions.isEmpty {
            let completions = pendingCompletions
            let refreshSnapshots = pendingSnapshots
            let refreshWeighIns = pendingWeighIns
            pendingCompletions.removeAll()
            pendingSnapshots = false
            pendingWeighIns = false
            if refreshSnapshots, health.canRefreshAppleHealth {
                await health.fetchImportedSnapshots()
                if scenario == nil {
                    await CoachProactiveNotifications.evaluate(health: health)
                }
            }
            if refreshWeighIns, health.canRefreshAppleHealth {
                await measurements.syncWeighIns(from: health.dataSource, through: health.now()) {
                    self.health.canRefreshAppleHealth
                }
            }
            for completion in completions {
                completion.resume()
            }
        }
        isRefreshing = false
    }
}
