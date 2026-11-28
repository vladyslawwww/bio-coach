import BioCoachCoach
import Testing

@Suite("BioCoachCoach Privacy")
struct BioCoachCoachTests {
    @Test("PrivacyRedactor strips email addresses before external LLM payloads")
    func redactsEmails() {
        let redactor = PrivacyRedactor()
        let output = redactor.redact("Send summary to athlete@example.com after leg day")
        #expect(output == "Send summary to [REDACTED_EMAIL] after leg day")
    }
}
