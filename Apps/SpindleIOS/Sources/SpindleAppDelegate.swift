import SpindleDomain
import SpindlePersistence
import SpindleSync
import UIKit
import UserNotifications

@MainActor
final class SpindleAppDelegate: NSObject, UIApplicationDelegate {
    /// Where a tapped notification or control leads. The window reads it once it is ready.
    static let linkKey = "spindle.notification.link"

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
        repository: scenario.map {
            MeasurementCheckInRepository(file: nil, initial: $0.initialMeasurements)
        } ?? .local
    )

    lazy var surfaces: SpindleSurfaces = {
        #if DEBUG
            if scenario != nil {
                return SpindleSurfaces(health: health, routine: AppLaunchScenario.reminderRoutine)
            }
        #endif
        return SpindleSurfaces(health: health)
    }()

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
        if scenario == nil {
            surfaces.connect()
        }
        startObservingHealth()
        Task {
            await SpindleNotification.registerCategories()
            #if DEBUG
                do {
                    try await AppLaunchScenario.sendRequestedReminder()
                } catch {
                    assertionFailure("Could not send the reminder of a UI test: \(error)")
                }
            #endif
        }
        return true
    }

    func applicationProtectedDataDidBecomeAvailable(_: UIApplication) {
        WatchLink.shared.retry()
    }

    /// The pattern a tapped notification was about, until the window shows it.
    static var openedPatternID: String?

    static func open(_ link: SpindleLink, patternID: String? = nil) {
        openedPatternID = patternID
        UserDefaults.standard.set(link.rawValue, forKey: linkKey)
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
                    await ClewProactiveNotifications.evaluate(health: health)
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
