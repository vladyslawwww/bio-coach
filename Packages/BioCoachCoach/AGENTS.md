# BioCoachCoach package rules

- **Allowed imports:** `Foundation`, `BioCoachDomain`, `BioCoachAnalytics`, `Darwin`, and `Glibc` (plus `FoundationNetworking` only if needed on non-Apple platforms; inject HTTP client protocols instead of `URLSession.shared` in core services).
- Every API key or bridge pairing token MUST be stored via `SecretStoreProtocol` (Keychain), NEVER `UserDefaults` or plaintext files.
- Every outbound payload to BYOK or `BioCoachMacBridge` MUST pass through `PrivacyRedactor`.
- AI coaches narrate deterministic `CoachPillarScores` and `CorrelationFinding` inputs; never let an LLM overwrite deterministic calculations.
- Apple Foundation Models integration is conditional on iOS 26+ and runtime availability. If unavailable or generation fails, preserve the deterministic offline action and show a calm status; never claim Apple Intelligence ran when it did not.
