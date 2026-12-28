import BioCoachCoach
import BioCoachDomain
import Foundation
import UserNotifications

let recoveryReminderDayKey = "recoveryDayID"
let recoveryReminderSnoozePrefix = "biocoach.recovery.snooze."
let recoveryReminderAcknowledgedPrefix = "biocoach.recovery.acknowledged."
let recoveryReminderFollowUpHandledPrefix = "biocoach.recovery.followUpHandled."
let recoveryReminderFollowUpKey = "recoveryFollowUp"

extension Notification.Name {
    static let bioCoachRecoveryReminderOpened = Self("bioCoachRecoveryReminderOpened")
    static let bioCoachRecoveryReminderSnoozed = Self("bioCoachRecoveryReminderSnoozed")
    static let bioCoachRecoveryReminderSettingsChanged = Self("bioCoachRecoveryReminderSettingsChanged")
}

enum RecoveryReminderNotificationError: Error {
    case permissionUnavailable
}

@MainActor
final class RecoveryReminderNotificationController: NSObject, RecoveryReminderScheduling,
    UNUserNotificationCenterDelegate
{
    static let shared = RecoveryReminderNotificationController()
    static let requestIdentifier = RecoveryReminderCoordinator.primaryIdentifier
    static let followUpIdentifier = RecoveryReminderCoordinator.followUpIdentifier
    static let discreetPreviewPreferenceKey = "biocoach.recovery.discreetPreview"
    static let enabledPreferenceKey = "biocoach.recovery.enabled"
    static let quietStartPreferenceKey = "biocoach.recovery.quietStart"
    static let quietEndPreferenceKey = "biocoach.recovery.quietEnd"

    static let categoryIdentifier = "biocoach.recovery"
    static let openActionIdentifier = "biocoach.recovery.open-today"
    static let snoozeActionIdentifier = "biocoach.recovery.snooze"

    let center = UNUserNotificationCenter.current()
    var inFlightWeeklyReviewAlerts: Set<String> = []
}

actor UserDefaultsRecoveryReminderStateStore: RecoveryReminderStateStoring {
    private let defaults: UserDefaults
    private let prefix = "biocoach.recovery.lifecycle."

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(dayID: String) async throws -> RecoveryReminderLifecycleState? {
        let saved: RecoveryReminderLifecycleState = if let data = defaults.data(forKey: key(dayID: dayID)) {
            try JSONDecoder().decode(RecoveryReminderLifecycleState.self, from: data)
        } else {
            RecoveryReminderLifecycleState(
                followUpFireDate: nil,
                followUpSent: false,
                acknowledged: false
            )
        }
        return RecoveryReminderLifecycleState(
            followUpFireDate: saved.followUpFireDate,
            followUpSent: saved.followUpSent || defaults.bool(
                forKey: recoveryReminderFollowUpHandledPrefix + dayID
            ),
            acknowledged: saved.acknowledged || defaults.bool(
                forKey: recoveryReminderAcknowledgedPrefix + dayID
            )
        )
    }

    func save(_ state: RecoveryReminderLifecycleState, dayID: String) async throws {
        try defaults.set(JSONEncoder().encode(state), forKey: key(dayID: dayID))
    }

    func clear(dayID: String) async throws {
        defaults.removeObject(forKey: key(dayID: dayID))
    }

    func loadSkippedActionIDs(dayID: String) async -> Set<String> {
        Set(defaults.stringArray(forKey: skippedKey(dayID: dayID)) ?? [])
    }

    func saveSkippedActionIDs(_ actionIDs: Set<String>, dayID: String) async {
        defaults.set(actionIDs.sorted(), forKey: skippedKey(dayID: dayID))
    }

    private func key(dayID: String) -> String {
        "\(prefix)\(dayID)"
    }

    private func skippedKey(dayID: String) -> String {
        "biocoach.recovery.skipped.\(dayID)"
    }
}

@MainActor
enum RecoveryReminderRuntime {
    static let coordinator = RecoveryReminderCoordinator(
        scheduler: RecoveryReminderNotificationController.shared,
        stateStore: UserDefaultsRecoveryReminderStateStore()
    )
}
