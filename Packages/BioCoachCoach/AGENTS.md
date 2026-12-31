# BioCoachCoach package rules

- **Allowed imports:** `Foundation`, `BioCoachDomain`, `BioCoachAnalytics`, `Darwin`, and `Glibc` (plus `FoundationNetworking` only if needed on non-Apple platforms; inject HTTP client protocols instead of `URLSession.shared` in core services).
- **BYOK-Only AI Harness (ADR-0012):** Support user-supplied API keys (OpenAI, Anthropic, Gemini) stored exclusively via `SecretStoreProtocol` (Keychain), NEVER `UserDefaults` or plaintext files. This package runs no local models; on-device speech lives in `BioCoachVoice`.
- **Full Harness Control:** Expose structured read/write tools so the AI can read chat history, progress, training, health, and schedule data and perform every mutation available to the user safely through repositories with undo support.
- Deterministic analytics (`BioCoachAnalytics`) remain the source of truth for scores, PRs, and correlations; never let an LLM overwrite deterministic calculations.
