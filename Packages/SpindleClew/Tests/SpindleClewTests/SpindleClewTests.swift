import SpindleClew
import Testing

@Suite("SpindleClew Privacy")
struct SpindleClewTests {
    @Test("PrivacyRedactor strips email addresses before external LLM payloads")
    func redactsEmails() {
        let redactor = PrivacyRedactor()
        let output = redactor.redact("Send summary to athlete@example.com after leg day")
        #expect(output == "Send summary to [REDACTED_EMAIL] after leg day")
    }
}
