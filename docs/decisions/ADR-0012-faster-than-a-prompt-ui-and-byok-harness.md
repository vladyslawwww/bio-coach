# ADR-0012: Faster-Than-a-Prompt UI Philosophy and BYOK-Only AI Harness

- **Status:** Accepted (supersedes [ADR-0004](ADR-0004-byo-sub-ai-architecture.md))
- **Date:** 2026-12-28
- **Decided by:** Owner

## Context
Even after a visual refresh, multi-section configuration forms, diagnostic panels, and text-heavy coaching settings still create high cognitive load. Maintaining parallel on-device Apple Foundation Models and MacBridge runtimes adds complexity without giving the user a unified AI workflow.

## Decision
1. **Faster-Than-a-Prompt UI Rule:** Build dedicated native UI only for actions that a user can complete faster (including cognitive load, learning time, and taps) than writing a short prompt, such as logging sets, running a rest timer, switching workout dates, checking progress charts, and 1-tap mood or routine logs.
2. **AI Chat Harness for Everything Else:** Complex planning, schedule edits, program adjustments, weekly reviews, setup tuning, and multi-step analysis live in a persistent AI chat harness instead of dense forms.
3. **Full App Control and Memory:** The AI harness remembers chat history and user progress, reads all on-device training, health, and schedule data, and exposes structured read/write tools to modify anything the user can modify (with atomic persistence and undo).
4. **BYOK-Only AI Runtime:** Remove on-device Apple Foundation Models, MacBridge, and other local model runtimes from `BioCoachIOS`. AI features run exclusively through user-supplied BYOK API keys (OpenAI, Anthropic, Gemini) stored in Keychain. All core training and health tracking remains 100% usable offline without a key.
5. **Delivery Order:** Ship a simple, FitNotes-grade gym training experience first (`#106`), then ship the complete BYOK AI chat harness and app-wide form declutter (`#107`).

## Alternatives Rejected
- **Rich native forms for every workflow:** Fails the cognitive-load test for busy and AuDHD users and turns screens into cluttered text walls.
- **On-device Foundation Models and MacBridge:** Fragments tool-calling capabilities, complicates settings, and splits AI memory across runtimes.

## Consequences
- Every new UI screen or form must pass the Faster-Than-a-Prompt test during design and review.
- Every user-mutable app entity must be reachable by AI harness tools using the same domain and persistence repositories.
- `BioCoachCoach` focuses strictly on Keychain-backed BYOK multi-turn chat, memory, and tool calling.
