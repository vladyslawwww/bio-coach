import SwiftUI

struct CoachingTrialReviewSection: View {
    @EnvironmentObject private var controller: CoachingTrialController

    var body: some View {
        CoachingTrialPanel(controller: controller, showsWeeklyDetails: true)
    }
}
