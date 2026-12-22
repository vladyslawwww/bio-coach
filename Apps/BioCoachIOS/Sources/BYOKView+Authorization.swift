import BioCoachCoach
import Foundation

extension BYOKView {
    func loadAuthorization() async {
        do {
            let grant = try await authorizationStore.authorization(for: platform.backendKind)
            authorization = grant
            sharesScoreBands = grant?.allowedCategories.contains(.scoreBands) == true
            sharesTrainingContext = grant?.allowedCategories.contains(.trainingContext) == true
            approvesFallback = grant?.approvedAsFallback == true
            maximumRequestCost = grant
                .map { NSDecimalNumber(decimal: $0.maximumRequestCost).stringValue } ?? ""
        } catch {
            authorization = nil
            sharesScoreBands = false
            sharesTrainingContext = false
            approvesFallback = false
            maximumRequestCost = ""
            status = "Could not read this provider's permission."
        }
    }

    func saveAuthorization() async {
        do {
            guard sharesScoreBands || sharesTrainingContext else {
                try await authorizationStore.revoke(for: platform.backendKind)
                authorization = nil
                approvesFallback = false
                status = "Provider permission revoked."
                return
            }
            guard let cost = Decimal(string: maximumRequestCost, locale: .current), cost >= 0 else {
                status = "Enter a valid maximum request cost."
                return
            }
            let grant = CoachProviderAuthorization(
                backendKind: platform.backendKind,
                allowedCategories: Set([
                    sharesScoreBands ? CoachDataCategory.scoreBands : nil,
                    sharesTrainingContext ? CoachDataCategory.trainingContext : nil,
                ].compactMap(\.self)),
                maximumRequestCost: cost,
                approvedAsFallback: approvesFallback
            )
            try await authorizationStore.save(grant)
            authorization = grant
            status = "Provider sharing permission saved."
        } catch {
            status = "Could not save this provider's permission."
        }
    }
}
