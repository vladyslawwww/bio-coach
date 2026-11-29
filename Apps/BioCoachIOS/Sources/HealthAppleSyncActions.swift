import BioCoachSync
import Foundation

extension HealthStore {
    func requestAuthorization() async {
        do {
            authStatus = try await dataSource.requestAuthorization()
            if authStatus == .sharingAuthorized {
                await reload()
            }
        } catch {
            bannerMessage = "Could not connect Apple Health. Manual check-in is available."
        }
    }

    func reload() async {
        guard authStatus == .sharingAuthorized else { return }
        let start = Calendar.current.date(byAdding: .day, value: -29, to: day) ?? day
        do {
            let fetched = try await dataSource.fetchSnapshots(from: start, to: day)
            imported = fetched.filter {
                $0.steps > 0 || $0.activeEnergyKcal > 0 || $0.sleep != nil || $0.nutrition != nil || $0
                    .heart != nil
                    || $0.didTrain
            }
            bannerMessage = imported.isEmpty ? "Apple Health returned no readable data." : nil
            updateSnapshots()
        } catch {
            bannerMessage = "Could not read Apple Health. Tap Retry to refresh."
        }
    }

    func retrySync() async {
        await reload()
    }
}
