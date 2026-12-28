/// Decides whether a late Fitatu correction changes a reviewed week's recommendation.
/// The caller persists alerted review IDs so the same review can alert at most once.
public struct WeeklyReviewCorrection: Equatable, Sendable {
    public struct Context: Sendable {
        public let hasLateFitatuEvidence: Bool
        public let notificationsAuthorized: Bool
        public let previouslyAlertedReviewIDs: Set<String>

        public init(
            hasLateFitatuEvidence: Bool,
            notificationsAuthorized: Bool,
            previouslyAlertedReviewIDs: Set<String>
        ) {
            self.hasLateFitatuEvidence = hasLateFitatuEvidence
            self.notificationsAuthorized = notificationsAuthorized
            self.previouslyAlertedReviewIDs = previouslyAlertedReviewIDs
        }
    }

    public let isAmended: Bool
    public let shouldAlert: Bool

    private init(isAmended: Bool, shouldAlert: Bool) {
        self.isAmended = isAmended
        self.shouldAlert = shouldAlert
    }

    public static func evaluate(
        reviewID: String,
        previousRecommendation: String,
        updatedRecommendation: String,
        context: Context
    ) -> Self {
        let isAmended = context.hasLateFitatuEvidence
        let recommendationChanged = previousRecommendation != updatedRecommendation
        let shouldAlert = isAmended && recommendationChanged && context.notificationsAuthorized &&
            context.previouslyAlertedReviewIDs.contains(reviewID) == false
        return Self(isAmended: isAmended, shouldAlert: shouldAlert)
    }
}
